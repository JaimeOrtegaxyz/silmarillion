import AppKit

struct SoundBrowser {
    static let kits=8
    static let groups=[kits,0,1,2,3,4,5,6,7]
    let row:Int,part:Int,slot:Int?,saved:[SoundPatch],previousKeys:Bool
    var group:Int, page=0, index:Int?=nil
    var choice:Selection?
    var compare=false,all=false
    var phrases=false,startedHere=false
    var personal=[Phrase]()
    var base:Phrase?
    var density=0.0,turn=0.0
    var groups:[Int] {
        if phrases {return PhraseFamily.allCases.map(\.rawValue)}
        return slot == nil ? Self.groups:[0,1,2,3,4,5,7]
    }
    func groupTitle(_ group:Int)->String {
        phrases ? PhraseFamily.allCases[group].name:Self.title(group)
    }
    var entries:[Selection] {
        if phrases {
            let options=group==PhraseFamily.saved.rawValue ? personal:Phrase.library.filter { $0.family.rawValue==group }
            return options.map(Selection.phrase)
        }
        if group==Self.kits { return Kit.factory.map(Selection.kit) }
        var patches=group==Family.user.rawValue ? saved:Bank.factory.filter { $0.family.rawValue==group }
        if let slot {
            patches=patches.filter { $0.model.native && $0.kit==nil }
            return patches.map { .slot(slot,$0) }
        }
        return patches.map(Selection.patch)
    }
    var pages:Int { max(1,(entries.count+15)/16) }
    static func title(_ group:Int)->String { group==kits ? "Kits":Family.allCases[group].name }
}

extension Surface {
    @objc func chooseSound() { if !help { openBrowser(selected) } }
    @objc func choosePhrase() {if !help {openBrowser(selected,phrases:true)}}
    func openBrowser(_ row:Int,slot:Int?=nil,phrases:Bool=false) {
        if browser != nil { closeBrowser(false) }
        resetInput()
        if m.recording { m.record() }
        select(row)
        let lane=m.lanes[row]
        let saved:[SoundPatch]
        do {saved=try Bank.read()} catch {report(error);return}
        let patch=slot.flatMap {lane.patch.kit?.slots[$0]}
        let title=patch?.name ?? m.name(row)
        let family=Bank.factory.first { $0.name==title }?.family ?? (lane.isNative ? .drum:.classic)
        let picked=lane.patch.kit != nil && slot==nil ? SoundBrowser.kits:family.rawValue
        let group=saved.contains(where:{ $0.name==title }) ? Family.user.rawValue:picked
        var b=SoundBrowser(row:row,part:m.section,slot:slot,saved:saved,previousKeys:rowKeys,group:group)
        if phrases {
            b.phrases=true
            do {b.personal=try Phrase.read()} catch {report(error);return}
            let type=lane.instrument(row)
            let preferred:PhraseFamily=lane.patch.kit != nil ? .kit:type.low ? .bass:
                lane.design.harmony != .single ? .chords:lane.canHold ? .fields:type.melodic ? .melody:.pulse
            b.group=preferred.rawValue
        } else {b.index=b.entries.firstIndex { $0.name==title }}
        if let index=b.index {b.page=index/16}
        notice="";noticeUntil=0
        browser=b
        rowKeys=true;hover=nil;pressed=nil;needsDisplay=true
    }
    func chooseGroup(_ n:Int) {
        guard var b=browser else {return}
        b.group=n;b.page=0
        b.index=b.choice.flatMap { choice in b.entries.firstIndex(where:{$0.name==choice.name}) }
        browser=b;needsDisplay=true
    }
    func trySound(_ index:Int) {
        guard var b=browser,b.entries.indices.contains(index) else {return}
        b.choice=b.entries[index]; b.index=index; b.page=index/16;b.compare=false
        if case .phrase(let pattern)=b.choice {
            b.base=pattern
            b.choice = .phrase(pattern.variation(density:b.density,turn:b.turn,seed:m.groove.seed))
            if !m.playing {b.startedHere=true}
        }
        browser=b
        m.auditionSound(b.choice,row:b.row)
        if b.phrases && !m.playing {m.play()}
        if !m.playing { hearSound(slot:b.slot ?? 0) }
        needsDisplay=true
    }
    func hearSound(slot:Int=0) {
        let row=browser?.row ?? selected
        let lane=m.effective(row)
        m.sound.send(.damp,row)
        m.sound.send(.tap,row,0,lane.tone,0.91,Double(slot+1))
        scopeUntil=now+3
    }
    func compareSound(_ original:Bool) {
        guard var b=browser,b.choice != nil else {return}
        b.compare=original;browser=b
        m.auditionSound(original ? nil:b.choice,row:b.row)
        if !b.phrases && !m.playing {hearSound(slot:b.slot ?? 0)}
        needsDisplay=true
    }
    func closeBrowser(_ apply:Bool) {
        guard let b=browser else {return}
        for i in 0..<8 { m.lift("keys-\(i)") }
        browser=nil;rowKeys=b.previousKeys;hover=nil;pressed=nil
        // Committing the already audible voice simply moves the same row
        // out of the override slot. Its envelope and reverb keep running.
        let commit=apply && b.choice != nil
        let continuing=commit && !b.compare && m.playing && (b.all || b.part==m.section)
        let switching=b.choice != nil && (!b.compare || commit)
        if !continuing && switching {m.sound.send(.damp,b.row)}
        m.trial=nil
        if b.startedHere && !apply {
            if m.playing {m.play()}
            m.launch(b.part)
        }
        if apply,let choice=b.choice {
            checkpoint()
            let parts=b.all ? Array(0..<4):[b.part]
            for part in parts {
                choice.apply(to:&m.bank[part][b.row])
                m.sound.sendLane(m.bank[part][b.row],4*part+b.row)
            }
            let lane=m.bank[b.part][b.row]
            if b.phrases {m.syncForm();editor = .steps;page=0}
            else if lane.canHold || lane.patch.kit != nil {m.groove.padModes[b.row]=1}
            rowKeys=lane.isNative || b.previousKeys
            upper=false
            inspectorTab=0;m.edited=true
            self.changed(choice.name+" on "+padKeys[b.row]+"   ·   "+(b.all ? "All sections":sections[b.part])+"   ·   ⌘Z to undo")
        }
        m.sync(b.row)
        if switching && !continuing {m.resumeHeld(b.row)}
        needsDisplay=true
    }
    func browserKey(_ event:NSEvent)->Bool {
        guard let b=browser else {return false}
        switch event.keyCode {
        case 53:closeBrowser(false)
        case 36,76:closeBrowser(true)
        case 123,124,125,126:
            let change=event.keyCode==123 ? -1:event.keyCode==124 ? 1:event.keyCode==125 ? 2:-2
            let n=b.index.map { min(b.entries.count-1,max(0,$0+change)) } ?? (16*b.page)
            trySound(n)
        case 48:
            let groups=b.groups
            let current=groups.firstIndex(of:b.group) ?? 0
            let next=(current+(event.modifierFlags.contains(.shift) ? groups.count-1:1))%groups.count
            chooseGroup(groups[next])
        default:
            let key=event.charactersIgnoringModifiers?.lowercased() ?? ""
            if key==" " {m.play();return true}
            if key=="i" || key=="y" {
                let change=(key=="y") != b.phrases
                closeBrowser(false)
                if change {openBrowser(selected,phrases:key=="y")}
                return true
            }
            if key=="o" {compareSound(!b.compare);return true}
            if key=="0" {m.panic();return true}
            if noteKeys.map({$0.lowercased()}).contains(key) { return false }
            return true
        }
        return true
    }
    func browserAction(_ a:Action,_ double:Bool,fineAdjust:Bool=false) {
        guard let b=browser else {return}
        switch a {
        case .bankGroup(let n):chooseGroup(n)
        case .bankEntry(let n):
            trySound(n)
            if double {closeBrowser(true)}
        case .bankCancel:closeBrowser(false)
        case .bankUse:closeBrowser(true)
        case .bankScope(let i):browser?.all=i==1
        case .bankPage(let n):
            browser?.page=max(0,min(b.pages-1,b.page+n));browser?.index=nil
        case .bankCompare:compareSound(!b.compare)
        case .audition:hearSound(slot:b.slot ?? 0)
        case .savePhrase:closeBrowser(false);savePhrase()
        case .bankLoad:closeBrowser(false);chooseSample()
        case .phraseDial(let i):
            if fineAdjust {fineStart=i==0 ? (b.density+1)/2:b.turn}
            else if let t=pressed {editPhrase(t,downPoint,i)}
        case .instrument:
            browser?.choice = .sample;closeBrowser(true)
        case .play,.bankTransport:m.play()
        case .note(let i):mouseKey=i;keyboard(true,i)
        default:break
        }
        needsDisplay=true
    }
    func saveSound() {
        let lane=m.lanes[selected]
        guard lane.instrument(selected) != .sample else {return}
        let dialog=NSAlert()
        dialog.messageText=lane.patch.kit==nil ? "Save sound":"Save kit"
        dialog.informativeText="Find it in Saved on any pad. The notes and the mix stay in this sketch."
        let input=NSTextField(frame:CGRect(x:0,y:0,width:290,height:25))
        input.stringValue=m.name(selected)
        dialog.accessoryView=input
        dialog.addButton(withTitle:"Save")
        dialog.addButton(withTitle:"Cancel")
        dialog.window.initialFirstResponder=input
        guard dialog.runModal() == .alertFirstButtonReturn else {return}
        let title=String(input.stringValue.trimmingCharacters(in:.whitespacesAndNewlines).prefix(36))
        guard !title.isEmpty else {return}
        do {
            var saved=try Bank.read()
            var name=title
            var n=2
            while (Bank.factory+saved).contains(where:{ $0.name==name }) || Kit.factory.contains(where:{$0.name==name}) {
                name=title+" "+String(n);n+=1
            }
            saved.insert(SoundPatch.capture(lane,row:selected,name:name),at:0)
            try Bank.write(saved)
            checkpoint()
            m.edit(selected) { $0.patch.label=name }
            changed("Saved "+name)
        } catch {report(error)}
    }
}

extension Surface {
    func drawBrowser(_ rect:CGRect) {
        guard let b=browser else {return}
        // Leave the live transport, the keys and the oscilloscope at full
        // contrast. A control outside the browser that won't act recedes.
        let shade=paper.alpha(0.5)
        if let play=targets.first(where:{$0.action == .play}) {
            let start=play.rect.maxX+3
            box(CGRect(x:start,y:0,width:bounds.maxX-start,height:Layout.header-1),shade)
        }
        let inactive=targets.filter { t in
            switch t.action {case .key,.keyTarget,.scale,.export:return true;default:return false}
        }
        for t in inactive {box(t.rect,shade)}
        if !onStage {
            let start=layoutMetrics.split+1
            let top=Double(rect.maxY)+1
            box(CGRect(x:start,y:top,width:Double(bounds.width)-start,height:Double(bounds.height)-Layout.foot-top),face.alpha(0.47))
        }
        targets.removeAll { target in
            if case .note=target.action { return onStage }
            return target.action != .play
        }
        let compact=rect.width<1040
        let inset=layoutMetrics.inset
        let rail=round(max(148,min(194,rect.width*0.163)))
        let split=layoutMetrics.split
        let top=rect.minY+54,base=rect.maxY-44
        let x=rail+inset
        box(rect,paper)
        box(CGRect(x:0,y:top,width:rail,height:base-top),face)
        box(CGRect(x:split,y:top,width:rect.width-split,height:base-top),white)
        for y in [top,base] {box(CGRect(x:0,y:y,width:rect.width,height:1),grid)}
        for a in [rail,split] {box(CGRect(x:a,y:top,width:1,height:base-top),grid)}
        let y=rect.minY+27
        box(CGRect(x:inset,y:y-11,width:23,height:22),accent,4)
        label(padKeys[b.row],inset+11.5,y,13,white,true,0.5,true)
        let title=b.slot.map { "Replace key "+noteKeys[$0] } ?? (b.phrases ? "Phrases":"Sounds")
        label(title,inset+34,y,15,black,true)
        let status=b.slot == nil ? (b.phrases ? "Keep the sound":"Keep the notes"):"Other keys stay as they are"
        if !compact {label(status,x,y,13,muted)}
        if b.slot==nil {
            segmented(CGRect(x:split-207,y:y-15,width:184,height:30),["Section "+sections[b.part],"All sections"],b.all ? 1:0) { .bankScope($0) }
        }
        let right=rect.maxX-inset
        let use=CGRect(x:right-127,y:y-15,width:127,height:30)
        button(CGRect(x:use.minX-95,y:use.minY,width:87,height:30),.bankCancel,"Cancel")
        let commit=b.slot==nil ? (b.phrases ? "Use phrase":"Use sound"):"Replace"
        button(use,.bankUse,commit,b.choice != nil,key:.enter,enabled:b.choice != nil)
        let entries=b.entries
        let rowH=min(38.0,(base-top-18)/9)
        for (i,n) in b.groups.enumerated() {
            let r=CGRect(x:10,y:top+9+rowH*Double(i),width:rail-20,height:rowH-2).aligned
            let item=Action.bankGroup(n),active=n==b.group
            target(r,item)
            if active || hover==item {box(r,active ? white:grid.alpha(0.57),6)}
            label(b.groupTitle(n),r.minX+12,r.midY,13,active ? accent:black,active)
            var group=b;group.group=n
            label(String(group.entries.count),r.maxX-11,r.midY,11,active ? accent:muted,false,1,true)
        }
        let total=split-x-inset, dx=(total-10)/2
        let count=max(0,min(16,entries.count-b.page*16))
        let detailed=b.phrases && count<=8
        let dy=detailed ? min(112,(base-top-18)/Double(max(3,(count+1)/2))):min(54,(base-top-18)/Double(max(5,(count+1)/2)))
        for j in 0..<count {
            let i=b.page*16+j,entry=entries[i]
            let cell=CGRect(x:x+Double(j%2)*(dx+10),y:top+9+Double(j/2)*dy,width:dx,height:dy-3).aligned
            let a=Action.bankEntry(i)
            target(cell,a)
            let active=b.index==i && !b.compare
            let fill=active ? wash:hover==a ? face:paper
            if active || hover==a { outline(cell,fill,active ? accent:face,6) }
            else {box(CGRect(x:cell.minX+6,y:cell.maxY+1,width:cell.width-12,height:1),grid.alpha(0.64))}
            if active {
                let point=CGPoint(x:cell.minX+12,y:detailed ? cell.minY+17:cell.midY)
                polygon([CGPoint(x:point.x-2,y:point.y-4),CGPoint(x:point.x+4,y:point.y),CGPoint(x:point.x-2,y:point.y+4)],accent)
            }
            let reserved=entry.name==entry.model ? 0:measure(entry.model,12)+12
            let name=clipped(entry.name,width:cell.width-reserved-34,size:13,strong:active)
            label(name,cell.minX+23,detailed ? cell.minY+17:cell.midY,13,active ? accent:black,active)
            if entry.name != entry.model {
                label(entry.model,cell.maxX-11,detailed ? cell.minY+17:cell.midY,12,active ? accent:muted,false,1)
            }
            if detailed,case .phrase(let phrase)=entry {
                let h=min(34,cell.height-41)
                let base=cell.midY+16+h*0.5
                let step=(cell.width-34)/Double(phrase.length)
                for n in 0..<phrase.length {
                    let value=phrase.events[n].map { $0.velocity==0 ? 0.71:$0.velocity }
                    let height=value.map {max(4,h*min(1,$0/1.1))} ?? 2
                    let rect=CGRect(x:cell.minX+23+step*Double(n),y:base-height,width:max(1,step-1.5),height:height)
                    box(rect,value==nil ? grid:active ? accent:black.alpha(0.84),min(1.5,rect.width/2))
                }
            }
        }
        if entries.isEmpty {
            label(b.phrases ? "No saved phrases yet":"No saved sounds yet",x+total/2,(top+base)/2-11,14,black,true,0.5)
            label(b.phrases ? "Save a written row here to use it with another sound.":"Choose Save in Design to reuse a sound.",x+total/2,(top+base)/2+12,13,muted,false,0.5)
        }
        let bottom=base+22
        shortcutLegend([(.tab,"Family"),(.letter("↑↓"),"Listen"),(.letter("O"),"Compare"),
                        (.letter("Esc"),"Cancel")],inset,bottom)
        if b.pages>1 {
            button(CGRect(x:split-96,y:bottom-14,width:33,height:28),.bankPage(-1),"‹")
            button(CGRect(x:split-58,y:bottom-14,width:33,height:28),.bankPage(1),"›")
        }
        if b.phrases {
            button(CGRect(x:right-157,y:bottom-14,width:157,height:28),.savePhrase,"Save original row…")
        } else if b.slot==nil {
            if m.clips[b.row] != nil {button(CGRect(x:right-217,y:bottom-14,width:103,height:28),.instrument(b.row),"Use sample")}
            button(CGRect(x:right-108,y:bottom-14,width:108,height:28),.bankLoad,"Load audio…")
        }
        let column=CGRect(x:split+inset,y:top+19,width:right-split-inset,height:base-top-38)
        if b.phrases {drawPhrase(column,b)} else {drawCandidate(column,b)}
    }
    private func drawCandidate(_ r:CGRect,_ b:SoundBrowser) {
        var lane=m.effective(b.row)
        let selectedSound=b.slot.flatMap {lane.patch.kit?.slots[$0]}
        if let selectedSound {selectedSound.apply(to:&lane)}
        let voice=lane.instrument(b.row)
        let name=selectedSound?.name ?? m.name(b.row)
        label(clipped(name,width:r.width-24,size:17),r.minX,r.minY+8,16,black,true)
        let sub=lane.patch.kit != nil ? "Kit  ·  A – K":voice.name+(voice.native ? "  ·  "+lane.design.play.name:"")
        label(sub,r.minX,r.minY+30,13,muted)
        let area=CGRect(x:r.minX,y:r.minY+49,width:r.width,height:min(145,r.height*0.36)).aligned
        let color=b.compare ? muted:accent
        if let kit=lane.patch.kit {
            drawKit(kit,lane,b.row,area,color,(stillTime ?? now)-last[b.row],preview:true)
        } else {
            previewWave.update(b.row,lane,m,self)
            let dx=area.width/Double(previewWave.peaks.count)
            let trace=NSBezierPath()
            for (j,v) in previewWave.peaks.enumerated() {
                let x=area.minX+(Double(j)+0.5)*dx
                trace.move(to:CGPoint(x:x,y:area.midY-v.y*area.height/2-0.5))
                trace.line(to:CGPoint(x:x,y:area.midY-v.x*area.height/2+0.5))
            }
            trace.lineWidth=max(0.9,dx)
            color.setStroke();trace.stroke()
        }
        let info:String
        if let kit=lane.patch.kit {
            if case .note(let i)=hover {info=noteKeys[i]+"   "+kit.slots[i].name+"  ·  "+kit.slots[i].model.name}
            else {info="Click a waveform to hear one sound"}
        } else if lane.isNative {
            let d=lane.design
            info=d.layer>0 ? d.reel.name+"  "+String(Int(d.layer*100))+"%   ·   "+d.harmony.name:d.harmony.name
        } else {info="Original voice"}
        label(clipped(info,width:r.width,size:12),r.minX,area.maxY+19,12,muted)
        previewButtons(r,b)
        if b.compare || m.playing {
            label(b.compare ? "Hearing the original":"Playing in the pattern",r.minX,r.maxY-48,12,accent)
        } else {
            let key=b.slot.map {noteKeys[$0]} ?? "A–K"
            shortcutLegend([(.letter(key),lane.patch.kit==nil ? "Play this sound":"Play this kit")],r.minX,r.maxY-48)
        }
    }
    private func previewButtons(_ r:CGRect,_ b:SoundBrowser) {
        let pair=CGRect(x:r.minX,y:r.maxY-28,width:r.width,height:28)
        if b.phrases {button(pair.column(0,of:2,gap:8),.bankTransport,m.playing ? "Stop":"Play")}
        else {button(pair.column(0,of:2,gap:8),.audition,"Listen")}
        button(pair.column(1,of:2,gap:8),.bankCompare,"Original",b.compare,key:.letter("O"),enabled:b.choice != nil)
    }
}

extension Surface {
    func editPhrase(_ t:Target,_ p:CGPoint,_ i:Int) {
        guard var b=browser,b.phrases,let base=b.base else {return}
        let x=faderValue(p.x,in:t.rect)
        if i==0 { b.density=fineStart==nil && abs(x-0.5)<0.025 ? 0:2*x-1 }
        else {b.turn=x}
        let choice=Selection.phrase(base.variation(density:b.density,turn:b.turn,seed:m.groove.seed))
        if b.compare || b.choice != choice {
            b.choice=choice;b.compare=false
            m.trial=(b.row,choice);m.sync(b.row)
        }
        browser=b;needsDisplay=true
    }
    func savePhrase() {
        let lane=m.lanes[selected]
        guard lane.count>0 else {changed("Write a note on this pad first.");return}
        let dialog=NSAlert()
        dialog.messageText="Save phrase"
        dialog.informativeText="The notes, their lengths and step settings can play on any pad."
        let input=NSTextField(frame:CGRect(x:0,y:0,width:290,height:25))
        input.stringValue=m.name+" "+sections[m.section]+" · "+padKeys[selected]
        dialog.accessoryView=input
        dialog.addButton(withTitle:"Save");dialog.addButton(withTitle:"Cancel")
        dialog.window.initialFirstResponder=input
        guard dialog.runModal() == .alertFirstButtonReturn else {return}
        let title=String(input.stringValue.trimmingCharacters(in:.whitespacesAndNewlines).prefix(36))
        guard !title.isEmpty else {return}
        do {
            var saved=try Phrase.read()
            var name=title
            var n=2
            while saved.contains(where:{ $0.name==name }) {name=title+" "+String(n);n+=1}
            saved.insert(Phrase(name,lane),at:0)
            try Phrase.write(saved)
            changed("Saved "+name+" in Phrases")
        } catch {report(error)}
    }
    func drawPhrase(_ r:CGRect,_ b:SoundBrowser) {
        let lane=m.effective(b.row)
        let title=b.compare || b.base==nil ? "Original":b.base!.name
        label(clipped(title,width:r.width,size:17),r.minX,r.minY+8,16,black,true)
        let summary="\(m.name(b.row))   ·   \(lane.count) hits / \(lane.length) steps"
        label(clipped(summary,width:r.width,size:13),r.minX,r.minY+29,13,muted)
        let chart=CGRect(x:r.minX,y:r.minY+48,width:r.width,height:max(53,r.height-204))
        let bars=max(2,Int(ceil(Double(lane.length)/16)))
        let w=r.width/16,h=min(42,chart.height/Double(bars))
        let step=lane.index(Int(m.position),m.origin)
        for i in 0..<lane.length {
            let rect=CGRect(x:chart.minX+Double(i%16)*w,y:chart.minY+Double(i/16)*h,width:w-2,height:h-3)
            box(rect,i%4==0 ? grid:face,2)
            let c=lane.cells[i]
            let active=m.playing && step==i
            if lane.has(i) {
                let v=c.velocity==0 ? 0.78:min(1,c.velocity/1.1)
                let y=rect.maxY-rect.height*v
                box(CGRect(x:rect.minX,y:y,width:rect.width,height:rect.height*v),active ? hot:b.compare ? black:accent,2)
            }
            if active {box(CGRect(x:rect.minX,y:rect.maxY+1,width:rect.width,height:2),hot)}
        }
        for i in 0...1 {
            let y=r.maxY-130+Double(i)*41
            let active=b.base != nil
            let ink=active ? black:muted
            label(i==0 ? "Density":"Variation",r.minX,y,12,ink)
            let value=i==0 ? b.density:b.turn
            label(String(Int((value*100).rounded())),r.maxX,y,12,ink,false,1,true)
            let x=i==0 ? 0.5*(1+value):value
            let rail=CGRect(x:r.minX,y:y+9,width:r.width,height:14)
            fader(rail,x,.phraseDial(i),centered:i==0,disabled:!active)
            if active {
                target(CGRect(x:r.minX,y:y-8,width:r.width,height:33),.phraseDial(i))
            }
        }
        previewButtons(r,b)
    }
}
