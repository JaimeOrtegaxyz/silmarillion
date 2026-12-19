import Foundation

struct Finger {
    let token:Int, row:Int, part:Int, degree:Int, tone:Double
    var step:Int?, start:Double
    var lastPoint:Int?
}

struct Gesture {
    let lane:Int, start:Double, offset:Int, mode:Int
    var x:Double, y:Double
    var original:Lane
    var generated:Lane?
    var written:Int?
    var lastNote:Int?
    var linked=false
    var absolute:Double
}

extension Machine {
    func stepForWriting(_ lane:Lane) -> (Int,Double,Int) {
        let pos=position, around=Int(pos.rounded())
        // Choose the nearest swung onset, then retain as much of the player's
        // timing as the Quantize control allows.
        let grid:(Int)->Double = { Double($0)+($0%2==1 ? self.groove.swing*0.5:0) }
        let n=(max(0,around-1)...around+1).min { abs(pos-grid($0))<abs(pos-grid($1)) } ?? around
        return (lane.index(n,origin),max(-0.45,min(0.45,(pos-grid(n))*(1-groove.quantize))),n)
    }
    func audition(_ row:Int,_ n:Int) {
        sound.send(.cell,row,Double(n))
    }
    // Every held finger owns a token. Releasing one note of a chord cannot
    // terminate its neighbours, even after changing the highlighted pad.
    func playNote(_ id:AnyHashable,_ row:Int,degree:Int,tone:Double,force:Double) {
        let lane=effective(row)
        if !lane.canHold {
            lift(id)
            tap(row,degree:degree,tone:tone,force:force)
            return
        }
        var previous:Int?
        if lane.design.play == .glide,let old=fingers[id] {
            finish(id)
            previous=old.token
        } else { lift(id) }
        let index=recording ? stepForWriting(lane).0:nil
        touchSerial=touchSerial%999_999+1
        let token=touchSerial*4+row
        tap(row,degree:degree,tone:tone,force:force,token:token)
        fingers[id]=Finger(token:token,row:row,part:section,degree:degree,tone:tone,step:index,start:position)
        if let previous { sound.send(.lift,previous) }
    }
    func bend(_ id:AnyHashable,tone:Double,force:Double) {
        guard let held=fingers[id] else {return}
        sound.send(.bend,held.token,0,tone,force)
        if recording, held.part==section, let step=held.step {
            let row=held.row
            let i=lanes[row].index(Int(position.rounded()),origin)
            guard held.lastPoint != nil || abs(tone-held.tone)>0.03 else {return}
            edit(row) { lane in
                if held.lastPoint==nil { lane.point(.tone,step,0) }
                lane.point(.tone,i,tone-held.tone)
            }
            fingers[id]?.lastPoint=i
        }
    }
    func finish(_ id:AnyHashable) {
        guard let held=fingers[id],let step=held.step else {return}
        let end=position-held.start
        let gate=max(0.125,min(64,(end*8).rounded()/8))
        let part=held.part, row=held.row
        if bank[part][row].has(step) {
            bank[part][row].cells[step].gate=gate
            if held.lastPoint != nil {
                let stop=(step+Int(gate.rounded())+1)%bank[part][row].length
                if held.lastPoint != stop { bank[part][row].point(.tone,stop,0) }
            }
            sound.sendLane(bank[part][row],4*part+row)
            edited=true
        }
        fingers[id]?.step=nil
    }
    func finishWriting() {
        for id in Array(fingers.keys) { finish(id) }
    }
    func lift(_ id:AnyHashable) {
        finish(id)
        if let finger=fingers.removeValue(forKey:id) { sound.send(.lift,finger.token) }
    }
    func tap(_ row:Int,degree:Int?,tone:Double,force:Double,token:Int?=nil) {
        let (n,delay,clockStep)=stepForWriting(lanes[row])
        let ahead=recording && clockStep>Int(position)
        sound.send(token == nil ? .tap:.touch,token ?? row,ahead ? 1:0,tone,force,Double((degree ?? -1)+1))
        if recording {
            let repeatTap=lastTap[row]==clockStep
            lastTap[row]=clockStep
            edit(row) { lane in
                lane.set(n,true)
                let previous=lane.cells[n].degrees
                let stack=repeatTap && (token != nil || lane.patch.kit != nil) && !previous.contains(degree ?? -1) && !previous.isEmpty
                lane.cells[n].rolls=repeatTap && !stack ? min(8,lane.cells[n].rolls+1):1
                lane.cells[n].setNotes((stack ? previous:[])+(degree.map { [$0] } ?? []))
                lane.cells[n].gate=nil
                lane.cells[n].velocity=force
                lane.cells[n].nudge=delay
                lane.cells[n].tone=tone
            }
        }
    }
    func start(_ id:AnyHashable,_ lane:Int,_ x:Double,_ y:Double,_ time:Double) {
        guard gestures[id]==nil else { return }
        let source=lanes[lane]
        let playMode=mode(lane)
        let axes=mapping(lane)
        let note=playMode==1 ? degreeAt(x,source):nil
        let tone=playMode==1 ? y:(playMode==0 && axes[0] == .tone ? x:source.tone)
        let force=0.38+0.78*y
        let offset=stepForWriting(source).0
        if let note { playNote(id,lane,degree:note,tone:tone,force:force) }
        else if playMode==0 { tap(lane,degree:nil,tone:tone,force:force) }
        else if !playing { play() }
        gestures[id]=Gesture(lane:lane,start:time,offset:offset,mode:playMode,x:x,y:y,original:lanes[lane],
                             lastNote:note,absolute:(Double(lane)+x)/4)
    }
    func degreeAt(_ x:Double,_ lane:Lane) -> Int {
        let notes=lane.patch.sound == .sample && lane.patch.slices>1 ? lane.patch.slices:8
        return max(0,min(notes-1,Int(x*Double(notes))))
    }
    func move(_ id:AnyHashable,_ x:Double,_ y:Double,absolute:Double? = nil) {
        guard var g=gestures[id] else { return }
        g.x=x; g.y=y; g.absolute=absolute ?? (Double(g.lane)+x)/4
        if g.mode==1 {
            let n=degreeAt(x,lanes[g.lane])
            if n != g.lastNote {
                playNote(id,g.lane,degree:n,tone:y,force:0.38+0.78*y)
                g.lastNote=n
            } else { bend(id,tone:y,force:0.38+0.78*y) }
        }
        gestures[id]=g
    }
    func end(_ id:AnyHashable) {
        lift(id)
        if let g=gestures.removeValue(forKey:id) {
            sync(g.lane)
            if g.mode==2 { updateGestures(g.start,linkOnly:true) }
        }
    }
    private func reshaped(_ g:Gesture) -> Lane {
        var lane=g.original
        let axes=mapping(g.lane)
        let values=[g.x,g.y]
        for axis in [Axis.density,.rotation,.tone,.decay,.level,.note,.colour,.pan] {
            guard let index=axes.firstIndex(of:axis) else { continue }
            let value=values[index]
            let n=Int((value*Double(lane.length-1)).rounded())
            switch axis {
            case .tone:
                lane.tone=value
                for j in 0..<lane.length where lane.cells[j].tone != nil { lane.cells[j].tone=value }
            case .density: lane.distribute(1+n,origin:g.offset)
            case .rotation: lane.rotate(n-lane.shift)
            case .decay:
                lane.voice.tail=value
                for j in 0..<lane.length where lane.cells[j].decay != nil { lane.cells[j].decay=value }
            case .level: lane.voice.gain=value
            case .colour: lane.patch.colour=value
            case .pan: lane.patch.pan=value*2-1
            case .note:
                let degree=degreeAt(value,lane)
                for j in 0..<lane.length where lane.has(j) { lane.cells[j].note=degree }
            }
        }
        return lane
    }
    // The first finger is the rhythmic source. Crossing it reverses the
    // displacement. The second finger's height brings the other row in.
    func linked(_ g:Gesture, to anchor:Gesture) -> Lane {
        let source=anchor.original
        let distance=g.absolute-anchor.absolute
        let shift=Int((distance*8).rounded())
        var lane=g.original
        for n in 0..<lane.length {
            let amount=Double((n*37+g.lane*11+groove.seed)%64)/64
            guard amount<g.y else { continue }
            let j=((n-shift)%source.length+source.length)%source.length
            lane.set(n,source.has(j))
            if source.has(j) { lane.cells[n]=source.cells[j] }
        }
        return lane
    }
    func updateGestures(_ time:Double,linkOnly:Bool=false) {
        let anchor=gestures.values.filter { $0.mode==2 }.min { $0.start<$1.start }
        for (id,g) in gestures {
            if linkOnly && g.mode != 2 { continue }
            let lane:Lane
            if g.mode==3 {
                lane=blended(g,toward:bank[blendSection][g.lane])
            } else if g.mode==2 {
                guard let a=anchor, a.lane != g.lane else {
                    if g.generated != nil {
                        gestures[id]?.generated=nil
                        gestures[id]?.linked=false
                        sync(g.lane)
                    }
                    continue
                }
                lane=linked(g,to:a)
                gestures[id]?.linked=true
            } else {
                guard g.mode==0, time-g.start>=0.245 else { continue }
                lane=reshaped(g)
            }
            let current=Int(position.rounded())
            let writing=recording && current != g.written
            guard g.generated != lane || writing else { continue }
            gestures[id]?.generated=lane
            if writing {
                let axes=mapping(g.lane)
                // Punch the moving finger's values into just the steps crossed.
                // Other bars and any unplayed part of the row survive.
                let start=max(current-lane.length+1,min(current,(g.written ?? (current-1))+1))
                for step in start...current {
                    let n=lane.index(step,origin)
                    bank[section][g.lane].set(n,lane.has(n))
                    guard lane.has(n) else { continue }
                    var cell=lane.cells[n]
                    if g.mode==0 && axes.contains(.tone) { cell.tone=lane.tone }
                    if g.mode==0 && axes.contains(.decay) { cell.decay=lane.voice.tail }
                    if g.mode==0 && axes.contains(.level) { cell.velocity=max(0.01,lane.voice.gain*1.2) }
                    bank[section][g.lane].cells[n]=cell
                }
                if g.mode==0 && axes.contains(.pan) { bank[section][g.lane].patch.pan=lane.patch.pan }
                if g.mode==0 && axes.contains(.colour) { bank[section][g.lane].patch.colour=lane.patch.colour }
                gestures[id]?.written=current
                edited=true
            }
            sync(g.lane)
            if !playing { play() }
        }
    }
    func commitHeld() {
        for i in 0..<4 where gestures.values.contains(where:{ $0.lane==i && $0.generated != nil }) {
            let live=effective(i)
            edit(i) { $0=live }
        }
    }
}

extension Machine {
    // Continuous changes to colour and pitch, discrete changes to timing.
    // The same stable threshold is crossed on the way back, so a gesture
    // can be retraced. The destination never changes the pad's clock or model.
    func blended(_ g:Gesture,toward b:Lane) -> Lane {
        let a=g.original, x=g.x
        var result=a
        func mix(_ from:Double,_ to:Double)->Double { from+(to-from)*x }
        result.tone=mix(a.tone,b.tone)
        result.voice.tail=mix(a.voice.tail,b.voice.tail)
        result.patch.colour=mix(a.patch.colour,b.patch.colour)
        result.patch.pan=mix(a.patch.pan,b.patch.pan)
        let density=abs(g.y-0.5)<0.055 ? 0:(g.y-0.5)*2
        for i in 0..<a.length {
            let j=i%b.length
            let threshold=Double((i*37+g.lane*17+groove.seed)%97+1)/98
            let other=x>=threshold
            var active=other ? b.has(j):a.has(i)
            let ca=a.cells[i], cb=b.cells[j]
            var cell=other ? cb:ca
            if a.has(i) && b.has(j) && x>0 && x<1 {
                if let na=ca.note,let nb=cb.note {
                    cell.note=Int(mix(Double(na),Double(nb)).rounded())
                }
                cell.nudge=mix(ca.nudge,cb.nudge)
                cell.tone=mix(ca.tone ?? a.tone,cb.tone ?? b.tone)
                cell.decay=mix(ca.decay ?? a.voice.tail,cb.decay ?? b.voice.tail)
                cell.velocity=mix(ca.velocity==0 ? 0.8:ca.velocity,cb.velocity==0 ? 0.8:cb.velocity)
            }
            let priority=Double((i*19+g.lane*5+groove.seed)%89+1)/90
            if density<0 && priority < -density && i%16 != 0 { active=false }
            if density>0 && priority<density {
                if !active && (a.has(i) || b.has(j)) {
                    active=true
                    cell=a.has(i) ? ca:cb
                } else if active && i%4 != 0 {
                    cell.rolls=max(cell.rolls,density>0.75 ? 3:2)
                }
            }
            result.set(i,active)
            if active { result.cells[i]=cell }
        }
        return result
    }
}
