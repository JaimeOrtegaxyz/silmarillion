import AppKit

extension Surface {
    static let studyOrder=[9,10,11,12,13,-3,-2,4,-1,5,6,7,8,0,1,2,3]
    static let repeatChoices=[1,2,4,8,16,0]
    static let takeLengths=[1,2,4,8,16,0]
    static let sliceCounts=[1,2,4,8,16]
    static let rowActions=["Copy row","Paste row","Double length","Reverse","Clear hits","Clear locks","Reset Shape","Mute","Solo","Pin"]
    func rowNames() -> [String] { (0..<4).map { padKeys[$0]+"  "+m.name($0) } }
    func select(_ i:Int) {
        if i != selected || m.lanes[i].patch.kit != nil { upper=false }
        selected=i
        if m.lanes[i].length<=page*16 && editor != .steps { page=0 }
        needsDisplay=true
    }
    func editMode(_ n:Int) {
        if n==2 { widePad=false }
        m.releaseAll()
        checkpoint()
        if n>=2 || m.groove.playMode>=2 {
            m.groove.playMode=n>=2 ? n:0
            if n<2 { m.groove.padModes[selected]=n }
        } else { m.groove.padModes[selected]=n }
        m.edited=true
        needsDisplay=true
    }
    func changeEditor(_ next:Editor) {
        if next != .takes { stopPreview() }
        if next == .design || (next == .notes && m.lanes[selected].isNative) {rowKeys=true}
        editor=next
        if next == .takes { browse() }
        needsDisplay=true
    }
    func setPage(_ n:Int) { page=max(0,min(n,3));follow=false;needsDisplay=true }
    func commitHeld() {
        guard m.gestures.values.contains(where:{ $0.generated != nil }) else {
            changed("Hold a pad to preview a pattern, then press V to keep it.")
            return
        }
        checkpoint()
        m.commitHeld()
        changed("Kept held rows in "+sections[m.section])
    }
    func keyboard(_ on:Bool,_ index:Int) {
        let id="keys-\(index)"
        if !on { m.lift(id) }
        if rowKeys {
            if on {
                let l=m.effective(selected)
                m.playNote(id,selected,degree:index+(upper ? 8:0),tone:l.tone,force:0.96)
            }
        } else {
            m.note(index,on)
            if on && m.recording { changed("Resonator goes to Catch. Press N to write the selected row.") }
        }
    }
    func changeKeyTarget() {
        for index in 0..<8 { m.lift("keys-\(index)") }
        for n in m.chord { m.note(n,false) }
        rowKeys.toggle()
        needsDisplay=true
    }
    func rowAction(_ n:Int) {
        let i=selected
        switch n {
        case 0: clipboard=m.lanes[i];clipboard?.patch.sound=m.lanes[i].instrument(i);changed("Copied "+padKeys[i]);return
        case 1:
            guard let lane=clipboard else { changed("Copy a row first.");return }
            if lane.patch.sound == .sample && m.clips[i] == nil {
                changed("Load a clip on this pad first.");return
            }
            checkpoint();m.edit(i){ $0=lane }
        case 2:
            checkpoint()
            let old=m.lanes[i].length
            m.edit(i){ $0.repeatTo(min(64,old*2)) }
            setPage(min(3,old/16))
        case 3:
            checkpoint()
            let source=m.lanes[i]
            m.edit(i) { l in
                for j in 0..<l.length {
                    let k=l.length-1-j
                    l.set(j,source.has(k))
                    l.cells[j]=source.cells[k]
                }
            }
        case 4: checkpoint();m.edit(i) { $0.clear() }
        case 5:
            checkpoint()
            m.edit(i){ $0.cells=Array(repeating:Cell(),count:64) }
        case 6:
            checkpoint()
            m.edit(i) { lane in
                for j in 0..<64 { parameter.reset(&lane.cells[j]) }
            }
        case 7: checkpoint();m.edit(i){ $0.voice.muted.toggle() }
        case 8: m.setSolo(m.solo==i ? nil:i)
        case 9: checkpoint();m.edit(i){ $0.patch.pinned.toggle() }
        default: break
        }
    }

    func popup(_ t:Target,_ choices:[String],_ current:Int = -1) {
        menuSection=m.section
        let menu=NSMenu()
        for (i,name) in choices.enumerated() {
            if t.action == .preset && [6,7,16].contains(i) {menu.addItem(.separator())}
            let item=menu.addItem(withTitle:name,action:#selector(choose(_:)),keyEquivalent:"")
            item.target=self; item.representedObject=t.action; item.tag=i
            if i==current { item.state = .on }
        }
        pressed=nil
        menu.popUp(positioning:nil,at:CGPoint(x:t.rect.minX,y:t.rect.maxY+3),in:self)
        hover=nil
        needsDisplay=true
    }
    func menu(for t:Target)->Bool {
        let lane=m.lanes[selected], voice=lane.voice
        switch t.action {
        case .preset:
            let examples=[-1:"Copper",-2:"Blank with these sounds",-3:"Jetty"]
            let choices=Self.studyOrder.map { examples[$0] ?? Machine.presets[$0].name }
            let current=examples.first { $0.value==m.title }?.key ?? m.preset
            popup(t,choices,Self.studyOrder.firstIndex(of:current) ?? -1)
        case .derive: popup(t,Machine.forms.map { $0+" → "+sections[(m.section+1)%4] })
        case .instrument(let i):openBrowser(i)
        case .axis(let i): popup(t,Axis.allCases.map { $0.name },m.mapping(selected)[i].rawValue)
        case .scale: popup(t,Machine.scales,m.scale)
        case .key: popup(t,Machine.noteNames,m.key)
        case .contour: popup(t,Machine.contours,voice.contour)
        case .rule: popup(t,Machine.rules,voice.rule)
        case .source: popup(t,["None"]+rowNames(),voice.rule==0 ? 0:voice.source+1)
        case .laneMenu: popup(t,rowNames(),selected)
        case .rowMenu: popup(t,Self.rowActions)
        case .field:
            let choices=Parameter.allCases.filter { $0 != .gate || (lane.isNative && lane.patch.kit==nil) }
            popup(t,choices.map { $0.name },parameter.rawValue)
        case .blendTarget:popup(t,["Next section"]+sections,(m.blendTarget ?? -1)+1)
        case .cycle:
            let labels=Self.repeatChoices.map { $0==0 ? "Evolve":"Every \($0) bar"+($0==1 ? "":"s") }
            popup(t,labels,Self.repeatChoices.firstIndex(of:m.groove.cycle) ?? -1)
        case .slices:
            let labels=Self.sliceCounts.map { $0==1 ? "One shot":String($0)+" slices" }
            let fit=lane.patch.fitBars ?? 0
            let choices=labels+["Chop to 1 bar","Chop to 2 bars","Chop to 4 bars","Shuffle slices"]
            popup(t,choices,fit==0 ? Self.sliceCounts.firstIndex(of:lane.patch.slices) ?? -1:5+([1,2,4].firstIndex(of:fit) ?? 0))
        case .duration(let i): popup(t,["Auto"]+(1...16).map { "\($0) bar"+($0==1 ? "":"s") },m.groove.bars[i])
        case .order(let j):
            if j<m.groove.order.count { popup(t,sections+["Remove"],m.groove.order[j]) }
            else { popup(t,sections) }
        case .duplicate: popup(t,sections.map { "Replace "+$0 })
        case .takeLength:
            let labels=Self.takeLengths.map { $0==0 ? "Recent audio":"Last \($0) bar"+($0==1 ? "":"s") }
            popup(t,labels,Self.takeLengths.firstIndex(of:takeBars) ?? -1)
        case .browseTakes:
            storage.refresh()
            if storage.files.isEmpty { changed("No saved takes yet. Press C after playing.");return true }
            popup(t,storage.files.map { $0.lastPathComponent },storage.files.firstIndex(where:{ $0==takeURL }) ?? -1)
        case .printTake: popup(t,sections.map { "Replace "+$0+" with up to 4 bars" })
        case .putTake: popup(t,rowNames().map { "Replace "+$0 })
        case .export:
            if exporting { return true }
            popup(t,["This section · \(m.bars(m.section)) bars","Chain · \(m.totalBars) bars","Loop · 1 bar","Loop · 2 bars","Loop · 4 bars","Loop · 8 bars","Loop · 16 bars","Save sketch…"])
        default: return false
        }
        return true
    }
    @objc func choose(_ item:NSMenuItem) {
        guard let a=item.representedObject as? Action else { return }
        let n=item.tag
        defer { needsDisplay=true }
        if designChoice(a,n) {return}
        switch a {
        case .preset:
            let index=Self.studyOrder[n]
            if index == -1 { openExample();return }
            if index == -3 { openJetty();return }
            if index == -2 {blankScore();return}
            checkpoint();m.load(index);fileURL=nil;page=0;selected=0;upper=false;editor = .steps;stopPreview()
            rowKeys=index>=Pieces.first
            changed(m.name+"   ·   ⌘Z returns to the previous sketch")
        case .derive:
            checkpoint();m.derive(n,from:menuSection)
            changed("Variation in "+sections[(menuSection+1)%4]+"   ·   ⌘Z to undo")
        case .instrument(let i):openBrowser(i)
        case .axis(let i):
            checkpoint()
            m.assign(Axis.allCases[n],dimension:i,row:selected,all:menuAll)
        case .scale: checkpoint();m.changeScale(n);m.edited=true
        case .key:
            checkpoint();m.groove.transpose=(n+4)%12-6
            m.changeScale(m.scale);m.edited=true
        case .contour: checkpoint();m.edit(selected) { $0.voice.contour=n }
        case .rule:
            checkpoint()
            m.edit(selected) { lane in
                let inactive=lane.voice.rule==0
                lane.voice.rule=n
                if n != 0 && lane.voice.source==selected { lane.voice.source=(selected+3)%4 }
                if n==1 && inactive && lane.voice.delay==0 { lane.voice.delay=1 }
            }
        case .source: checkpoint();setSource(n==0 ? nil:n-1,for:selected)
        case .laneMenu: select(n)
        case .rowMenu: rowAction(n)
        case .field: parameter=Parameter.allCases[n]
        case .blendTarget:m.blendTarget=n==0 ? nil:n-1
        case .cycle: checkpoint();m.groove.cycle=Self.repeatChoices[n];m.syncGroove();m.edited=true
        case .slices:
            checkpoint()
            if n<5 { m.edit(selected) { $0.patch.slices=Self.sliceCounts[n];$0.patch.fitBars=nil } }
            else if n<8 {
                m.chop(selected,bars:1<<(n-5))
                page=0
                changed("16 slices fitted to tempo. Use Notes to rearrange, ⌘Z to undo.")
            } else {
                m.shuffleSlices(selected)
                changed("Shuffled the slice order. ⌘Z returns to the previous break.")
            }
            if n != 0 { m.groove.padModes[selected]=1; if m.groove.playMode>=2 { m.groove.playMode=0 } }
        case .duration(let i):
            checkpoint();m.groove.bars[i]=n;m.syncForm();m.edited=true
        case .order(let j):
            if n==4 && m.groove.order.count==1 { return }
            checkpoint()
            if n==4 { m.groove.order.remove(at:j) }
            else if j==m.groove.order.count { m.groove.order.append(n) }
            else { m.groove.order[j]=n }
            m.syncForm();m.edited=true
        case .duplicate(let i):
            checkpoint()
            m.bank[n]=m.bank[i];m.groove.bars[n]=m.groove.bars[i];m.shiftPart(n,m.degreeShift(i))
            for row in 0..<4 { m.sound.sendLane(m.bank[n][row],4*n+row) }
            m.syncForm();m.edited=true
            changed("Copied "+sections[i]+" to "+sections[n])
        case .takeLength: takeBars=Self.takeLengths[n]
        case .browseTakes:
            let url=storage.files[n]
            do { show(try Take.read(from:url),url:url) } catch { report(error) }
        case .printTake: printSelected(n)
        case .putTake: resample(n)
        case .export:
            if n==0 { exportLoop() }
            else if n==1 { exportForm() }
            else if n==7 { savePatternAs() }
            else { export(bars:1<<(n-2),form:false) }
        default:break
        }
    }
}

extension Surface {
    @objc func blankScore() {
        checkpoint()
        resetInput()
        if m.playing {m.play()}
        var lanes=m.lanes
        for k in lanes.indices {
            lanes[k].clear()
            lanes[k].length=16;lanes[k].voice.rule=0;lanes[k].voice.muted=false
            lanes[k].patch.pinned=false
            lanes[k].connection=nil
        }
        m.sound.send(.hush,0)
        m.bank=Array(repeating:lanes,count:4)
        m.groove.order=[0,1,2,3]
        m.groove.bars=[0,0,0,0]
        m.groove.degrees=nil
        m.groove.playMode=0;m.root=0
        m.section=0;m.queued=nil;m.title="Untitled";m.solo=nil
        m.setChain(false);m.syncBank();m.edited=true
        page=0;fileURL=nil;rowKeys=true;editor = .steps
        changed("Kept the four sounds. Press Return to record or ⌘Z to restore the sketch.")
    }
}
