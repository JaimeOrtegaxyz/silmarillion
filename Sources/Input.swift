import AppKit

private let drums = ["q","w","e","r"], keys = ["a","s","d","f","g","h","j","k"]
private func unit(_ v: Double) -> Double { min(1,max(0,v)) }

extension Surface {
    func frameTick() {
        let t = now
        m.update(t)
        for i in 0..<4 {
            let n = synthHit(m.sound.core,Int32(i))
            if counts[i] != n { last[i] = t; counts[i] = n }
        }
        if m.playing || !m.chord.isEmpty || !m.fingers.isEmpty || last.contains(where:{ t-$0 < 0.1 }) { scopeUntil=t+2.5 }
        if m.playing && follow && pressed==nil {
            let lane=m.lanes[selected]
            page=lane.length>16 ? lane.index(Int(m.position),m.origin)/16:m.partBar%4
        }
        if t>noticeUntil && !notice.isEmpty { notice="";needsDisplay=true }
        if t-lastRecoveryCheck>3 {
            lastRecoveryCheck=t
            recovery.update(m,time:t)
        }
        if takePlayer?.isPlaying==false { takePlayer=nil;needsDisplay=true }
        let moving=feel.isMoving(t)
        if !help && (t<scopeUntil || moving || takePlayer != nil) { needsDisplay=true }
    }
    func trackingMode(_ on: Bool) {
        guard track != on else { return }
        track = on
        hover = nil
        if on, let window, let screen = NSScreen.screens.first {
            let p = window.convertPoint(toScreen:convert(CGPoint(x:bounds.midX,y:bounds.midY),to:nil))
            CGWarpMouseCursorPosition(CGPoint(x:p.x,y:screen.frame.height-p.y))
            if CGAssociateMouseAndMouseCursorPosition(0) == .success {
                NSCursor.hide()
                pointerHidden = true
            }
        } else {
            if pointerHidden {
                CGAssociateMouseAndMouseCursorPosition(1)
                NSCursor.unhide()
                pointerHidden = false
            }
            for id in touches { m.end(id) }
            touches.removeAll()
        }
        needsDisplay = true
    }
    func resetInput() {
        dismissMenu()
        if browser != nil { closeBrowser(false) }
        trackingMode(false)
        m.releaseAll()
        mouseKey=nil;hotCell=nil;fineStart=nil
        held.removeAll()
        pressed = nil
        needsDisplay = true
    }
    func toggleHelp() {
        resetInput()
        help.toggle()
        helpPage=0
    }
    override func touchesBegan(with event: NSEvent) {
        guard track else { return }
        for touch in event.touches(matching:.began,in:self) {
            let p = touch.normalizedPosition, k = widePad ? selected:min(3,Int(p.x*4))
            let id = AnyHashable(touch.identity as! NSObject)
            select(k); touches.insert(id)
            m.start(id,k,widePad ? unit(p.x):unit(p.x*4-Double(k)),unit(p.y),now)
        }
    }
    override func touchesMoved(with event: NSEvent) {
        guard track else { return }
        for touch in event.touches(matching:.moved,in:self) {
            let id = AnyHashable(touch.identity as! NSObject)
            guard let g = m.gestures[id] else { continue }
            let p = touch.normalizedPosition
            m.move(id,widePad ? unit(p.x):unit(p.x*4-Double(g.lane)),unit(p.y),absolute:p.x)
        }
    }
    override func touchesEnded(with event: NSEvent) {
        for touch in event.touches(matching:.ended,in:self) {
            let id = AnyHashable(touch.identity as! NSObject)
            touches.remove(id)
            m.end(id)
        }
    }
    override func touchesCancelled(with event: NSEvent) {
        for id in touches { m.end(id) }
        touches.removeAll()
    }
    override func keyDown(with e: NSEvent) {
        guard !e.modifierFlags.contains(.command) else {return}
        if menuKey(e) || browserKey(e) { return }
        guard !e.isARepeat else {return}
        let key = e.charactersIgnoringModifiers?.lowercased() ?? ""
        if e.keyCode == 53 {
            if help { toggleHelp() } else { resetInput() }
            return
        }
        if e.characters == "?" { toggleHelp(); return }
        guard !help,held.insert(key).inserted else { return }
        switch key {
        case "i":chooseSound()
        case "y":choosePhrase()
        case "t": trackingMode(!track)
        case " ": stopPreview();m.play()
        case "c": captureRecent()
        case "v": commitHeld()
        case "l": toggleGlobalMode(2)
        case "b": toggleGlobalMode(3)
        case "u": toggleWide()
        case "\t": toggleStage()
        case "n": changeKeyTarget()
        case "p": editMode(m.mode(selected)==1 ? 0:1)
        case "[": setPage(page-1)
        case "]": setPage(page+1)
        case "z": rowAction(7)
        case "x": rowAction(8)
        case "0": m.panic();stopPreview()
        default:
            if e.keyCode==36 { stopPreview();toggleRecording() }
            if let n=Int(key), (1...4).contains(n) { m.launch(n-1) }
            if let i=drums.firstIndex(of:key) {
                select(i)
                let x=m.mode(i)==1 ? 0.05:m.lanes[i].tone
                m.start(key,i,x,0.53,now)
            }
            if let i=keys.firstIndex(of:key) { keyboard(true,i) }
        }
        needsDisplay=true
    }
    override func keyUp(with e:NSEvent) {
        let key=e.charactersIgnoringModifiers?.lowercased() ?? ""
        guard held.remove(key) != nil else { return }
        if let i=keys.firstIndex(of:key) { keyboard(false,i) }
        m.end(key)
        needsDisplay=true
    }
    override func flagsChanged(with e: NSEvent) {
        let held=e.modifierFlags.contains(.shift) && !e.modifierFlags.contains(.command)
        if (!help && browser==nil && picker==nil) || (!held && m.repeating) {
            m.freeze(held);needsDisplay=true
        }
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area = tracking { removeTrackingArea(area) }
        let area = NSTrackingArea(rect:.zero,options:[.activeInKeyWindow,.inVisibleRect,.mouseMoved,.mouseEnteredAndExited],
                                  owner:self,userInfo:nil)
        addTrackingArea(area)
        tracking = area
    }
    func find(_ p: CGPoint) -> Target? {
        targets.last { ($0.action == .trimTake ? $0.rect.insetBy(dx:-6,dy:0):$0.rect).contains(p) }
    }
    override func mouseMoved(with event: NSEvent) {
        if track { return }
        let p = convert(event.locationInWindow,from:nil)
        feel.pointer = p
        if picker != nil {moveInMenu(p);return}
        let a = find(p)?.action
        if case .pad = a { needsDisplay = true }
        if case .pitch = a { needsDisplay = true }
        if case .motionPoint = a { needsDisplay=true }
        if hover != a { hover = a; needsDisplay = true }
    }
    override func mouseExited(with event: NSEvent) { hover=nil;picker?.highlighted=nil;needsDisplay=true }
    override func mouseDown(with e:NSEvent) {
        guard !track else { return }
        let p=convert(e.locationInWindow,from:nil)
        if menuDown(p,option:e.modifierFlags.contains(.option)) {return}
        guard let t=find(p) else { return }
        feel.pointer=p; downPoint=p; moved=false;pressed=t;fineStart=nil
        paintLane = -1
        hotCell=nil;lastPitch=nil;lastFraction=nil
        menuAll=e.modifierFlags.contains(.option)
        polyEditing=false
        if browser != nil { browserAction(t.action,e.clickCount>1,fineAdjust:e.modifierFlags.contains(.option));return }
        if designMenu(t) || menu(for:t) { return }
        let option=e.modifierFlags.contains(.option)
        switch t.action {
        case .kitTrim,.kitReset,.mute,.degreeShift,.number,.bpm,.slider,.step,.delay,.chain,.tune,.seed,.pitch,.shape,.trim,.reverse,.reroll,.design,.motionPoint,.resetCurve,.sustain: checkpoint()
        default: break
        }
        switch t.action {
        case .play:stopPreview();m.play()
        case .track:trackingMode(true)
        case .record:stopPreview();toggleRecording()
        case .freeze:m.freeze(true)
        case .bpm:initial=m.bpm
        case .help:toggleHelp()
        case .helpPage(let n):helpPage=n
        case .section(let n):m.launch(n)
        case .chain:m.setChain(!m.chain);m.edited=true
        case .delay:initial=m.lanes[selected].voice.delay
        case .pad(let i):
            select(i)
            let strip=playSpan(i,t.rect)
            m.start("mouse",i,unit((p.x-strip.minX)/strip.width),unit((t.rect.maxY-p.y)/t.rect.height),now)
        case .note(let i):mouseKey=i;keyboard(true,i)
        case .select(let i),.padSelect(let i):select(i)
        case .mute(let i):
            if option || m.solo==i {m.setSolo(m.solo==i ? nil:i)}
            else {m.edit(i){$0.voice.muted.toggle()}}
        case .number(let i,let parameter):
            select(i)
            let l=m.lanes[i]
            initial=[l.length,l.count,l.shift][parameter]
        case .step(let i,let n):
            select(i)
            paintStep=n
            if option { drag(t,p) }
            else {
                paintLane=i
                painted = !m.lanes[i].has(n)
                paint(i,n)
                if painted && !m.playing { m.audition(i,n) }
            }
        case .clear:rowAction(4)
        case .slider(let i):
            if option {fineStart=sliderValue(i)} else {drag(t,p)}
        case .tab(let next):changeEditor(next)
        case .page(let n):setPage(n)
        case .follow:follow.toggle()
        case .inspector(let n):inspectorTab=n
        case .mode(let n):
            if option { checkpoint();m.releaseAll();m.groove.playMode=n;m.groove.padModes=[:];m.edited=true; if n==2 { widePad=false } }
            else { editMode(n) }
        case .degreeShift(let i):initial=m.degreeShift(i)
        case .tune:initial=m.lanes[selected].patch.tune
        case .solo:rowAction(8)
        case .pin:rowAction(9)
        case .keyTarget:changeKeyTarget()
        case .upper:upper.toggle()
        case .phrases:choosePhrase()
        case .curve(let i):motionAxis=Motion.allCases[i]
        case .motionPoint:erasing=option || e.clickCount>1;curveDrag(p)
        case .resetCurve:m.edit(selected){$0.removeCurve(motionAxis)}
        case .design(let id):
            if option {fineStart=Dial.allCases[id].position(m.lanes[selected])} else {editDesign(t,p,id)}
        case .slot(let i):kitSlot=i;openBrowser(selected,slot:i)
        case .playSlot(let i):kitSlot=i;hearSound(slot:i)
        case .kitReset:m.edit(selected) { $0.patch.kit?[kitSlot]=KitTrim() }
        case .kitTrim(let i):
            if let mix=m.lanes[selected].patch.kit?[kitSlot] {initial=[mix.level,mix.tune,mix.pan][i]}
        case .audition:hearSound()
        case .storeSound:saveSound()
        case .sustain(let i):
            if option || e.clickCount>1 {m.edit(selected) { $0.cells[i].gate=nil }}
        case .pitch(let n),.shape(let n):
            let l=m.lanes[selected]
            let k=min(7,Int(unit((t.rect.maxY-p.y)/t.rect.height)*8))+(upper && l.patch.kit==nil ? 8:0)
            if editor == .notes && l.isNative && (l.patch.kit != nil && !option || e.modifierFlags.contains(.command)) {
                polyEditing=true
                changeStack(n,k);hotCell=n;lastPitch=k
                break
            }
            erasing=option || (editor == .notes && m.lanes[selected].has(n) && m.lanes[selected].cells[n].note==k)
            detailDrag(p)
        case .resetField:rowAction(6)
        case .seed:initial=m.groove.seed
        case .reroll:
            let offset=Int.random(in:1...9999)
            m.groove.seed=(m.groove.seed+offset)%10000
            m.syncGroove();m.edited=true
        case .trim(let i,_):select(i)
        case .reverse:m.edit(selected) { $0.patch.reverse.toggle() }
        case .importSample:chooseSample()
        case .addPart(let i):
            if m.groove.order.count<16 {
                checkpoint();m.groove.order.append(i);m.syncForm();m.edited=true
            } else { changed("The order has 16 entries. Click an entry to change it.") }
        case .shorten:
            if m.groove.order.count>1 {checkpoint();m.groove.order.removeLast();m.syncForm();m.edited=true}
        case .trimTake:
            if e.clickCount>1 { cut=nil;dragAnchor=nil;stopPreview() }
            else { freeTrim=option;editRange(t,p,begin:true) }
        case .saveCut:
            if !writingTake,let take=selectedTake?.cropped(cut) { writeTake(take) }
        case .take:captureRecent()
        case .playTake:listen()
        case .revealTake:
            if let url=takeURL { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            else if FileManager.default.fileExists(atPath:storage.directory.path) { NSWorkspace.shared.open(storage.directory) }
            else { changed("Press C after playing to create your Takes folder.") }
        case .commit:commitHeld()
        case .focus:toggleStage()
        case .wide:toggleWide()
        default:break
        }
        needsDisplay=true
    }
    func paint(_ i:Int,_ n:Int) {
        m.edit(i) { lane in
            if painted && n>=lane.length { lane.length=n+1 }
            for j in min(n,paintStep)...max(n,paintStep) { lane.set(j,painted) }
        }
        paintStep=n
    }
    func adjust(_ action:Action,_ value:Int) {
        switch action {
        case .kitTrim(let n):
            m.edit(selected) { lane in
                if n==0 {lane.patch.kit?[kitSlot].level=max(0,min(150,value))}
                if n==1 {lane.patch.kit?[kitSlot].tune=max(-24,min(24,value))}
                if n==2 {lane.patch.kit?[kitSlot].pan=max(-100,min(100,value))}
            }
        case .bpm:m.bpm=max(40,min(240,value));m.tempo();m.edited=true
        case .delay:m.edit(selected) { $0.voice.delay=max(0,min(15,value)) }
        case .seed:m.groove.seed=max(0,min(9999,value));m.syncGroove();m.edited=true
        case .degreeShift(let i):m.shiftPart(i,value)
        case .tune:m.edit(selected) { $0.patch.tune=max(-24,min(24,value)) }
        case .number(let i,let n):
            m.edit(i) { l in
                if n==0 { l.length=max(1,min(64,value));l.shift%=l.length }
                else if n==1 { l.distribute(max(0,min(l.length,value)),origin:l.shift) }
                else { l.rotate(value-l.shift) }
            }
        default:break
        }
    }
    func drag(_ t:Target,_ p:CGPoint) {
        let y=unit((t.rect.maxY-p.y)/t.rect.height)
        switch t.action {
        case .slider(let i):
            let x=faderValue(p.x,in:t.rect)
            switch i {
            case 0:m.edit(selected) { $0.tone=x }
            case 1:m.edit(selected) { $0.voice.tail=x }
            case 2:m.edit(selected) { $0.voice.gain=x }
            case 3:m.scatter=x;m.tempo()
            case 4:m.room=x;m.mix()
            case 5:m.volume=x;m.mix()
            case 6:m.edit(selected) { $0.patch.pan=fineStart==nil && abs(x-0.5)<0.025 ? 0:x*2-1 }
            case 7:m.edit(selected) { $0.patch.colour=x }
            case 8:m.groove.swing=x;m.syncGroove()
            case 9:m.groove.quantize=x
            case 10:m.groove.echo=x;m.syncGroove()
            case 11:m.groove.feedback=x*0.85;m.syncGroove()
            default:break
            }
            m.edited=true
        case .select:
            if hypot(p.x-downPoint.x,p.y-downPoint.y)>4 { moved=true }
        case .pad(let i):
            let strip=playSpan(i,t.rect)
            let across=Double((p.x-t.rect.minX)/t.rect.width)
            m.move("mouse",unit((p.x-strip.minX)/strip.width),y,absolute:unit((Double(i)+across)/4))
        case .trim(let i,let right):
            let area=padFrames[i].insetBy(dx:12,dy:0)
            let value=unit((p.x-area.minX)/area.width)
            m.edit(i) { l in
                if right { l.patch.end=min(1,max(l.patch.start+0.01,value)) }
                else { l.patch.start=max(0,min(l.patch.end-0.01,value)) }
            }
        case .note:
            if case .note(let n)=find(p)?.action, mouseKey != n {
                if let old=mouseKey { keyboard(false,old) }
                mouseKey=n;keyboard(true,n)
            }
        case .phraseDial(let i):editPhrase(t,p,i)
        case .motionPoint:curveDrag(p)
        case .sustain(let n):stretch(n,p)
        case .design(let id):editDesign(t,p,id)
        case .pitch,.shape:
            if !polyEditing {detailDrag(p)}
            else if m.lanes[selected].patch.kit != nil,case .pitch(let n)=find(p)?.action,
                    let rect=targets.first(where:{$0.action == .pitch(n)})?.rect {
                let pitch=min(7,Int(unit((rect.maxY-p.y)/rect.height)*8))
                if n != hotCell || pitch != lastPitch { changeStack(n,pitch);hotCell=n;lastPitch=pitch }
            }
        case .trimTake:editRange(t,p,begin:false)
        case .step(let i,let n):
            if paintLane<0 {
                m.edit(i) { lane in
                    lane.length=max(lane.length,n+1);lane.set(n,true)
                    lane.cells[n].velocity=0.12+y*1.08
                }
            } else if case .step(let k,let j)=find(p)?.action,k==i,j != paintStep {paint(i,j)}
        case .kitTrim(let n):
            let delta=Int((downPoint.y-p.y)/(n==1 ? 4:1))
            if delta != 0 {moved=true}
            if moved {adjust(t.action,initial+delta)}
        case .number,.delay,.bpm,.seed,.tune,.degreeShift:
            let delta=Int((downPoint.y-p.y)/4)
            if delta != 0 { moved=true }
            if moved { adjust(t.action,initial+delta) }
        default:break
        }
        needsDisplay=true
    }
    override func mouseDragged(with e:NSEvent) {
        let p=convert(e.locationInWindow,from:nil)
        feel.pointer=p
        if picker != nil {dragInMenu(p);return}
        if let t=pressed {
            if t.action == .takeAudio || t.action == .takeMIDI { dragFile(t,e) }
            else { drag(t,p) }
        }
    }
    override func mouseUp(with e:NSEvent) {
        let point=convert(e.locationInWindow,from:nil)
        fineStart=nil
        if picker != nil {menuUp(point);return}
        if let source=routing { finishRoute(from:source,at:point) }
        if pressed?.action == .takeAudio || pressed?.action == .takeMIDI {
            changed("Drag this button to a DAW or Finder to copy the selected range.")
        }
        hover=track ? nil:find(point)?.action
        if let t=pressed,!moved { adjust(t.action,initial+(downPoint.y<t.rect.midY ? 1:-1)) }
        if case .kitTrim=pressed?.action,!m.playing {hearSound(slot:kitSlot)}
        if let i=mouseKey { keyboard(false,i);mouseKey=nil }
        if pressed?.action == .freeze { m.freeze(false) }
        m.end("mouse")
        pressed=nil
        needsDisplay=true
    }
}
