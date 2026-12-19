import AVFoundation

final class Machine {
    static let scales=["Minor 7","Phrygian","Open fifths","Split octave","Natural minor","Major","Dorian","Whole tone","Chromatic"]
    static let contours=["Root","Rise / fall","Skip","Octaves"]
    static let rules=["Free","Answer","Avoid","Accent"]
    static let modes=["Rhythm","Notes","Link","Blend"]
    static let noteNames=["C","C♯","D","E♭","E","F","F♯","G","A♭","A","B♭","B"]
    static func name(_ midi:Int) -> String { noteNames[midi%12]+String(midi/12-1) }
    let sound=Sound()
    var bank=sections(presets[0].lanes)
    var section=0, queued:Int?, chain=false
    var scale=0
    var axes:[Axis]=[.tone,.density]
    var groove=Groove()
    var clips:[Int:AudioClip]=[:]
    var preset=0, bpm=presets[0].tempo
    var title:String?
    var name:String { title ?? Self.presets[preset].name }
    var playing=false, recording=false, repeating=false
    var scatter=0.43, room=0.32, volume=0.72
    var gestures=[AnyHashable:Gesture]()
    var fingers=[AnyHashable:Finger]()
    var touchSerial=0
    var trial:(row:Int,sound:Selection)?
    func auditionSound(_ choice:Selection?,row:Int) {
        sound.send(.damp,row)
        trial=choice.map { (row,$0) }
        sync(row)
        resumeHeld(row)
    }
    // When comparing a long pad in context, enter the written chord at the
    // current playhead. Never resequence previous drum strikes or flurries.
    func resumeHeld(_ row:Int) {
        let lane=effective(row)
        guard ready,lane.isNative,lane.patch.kit==nil else {return}
        let now=position,step=Int(now),since=origin
        for n in 0..<min(lane.length,step+1) {
            let clockStep=step-n
            if lane.length>16 && clockStep<since {break}
            let i=lane.index(clockStep,since)
            if !lane.has(i) {continue}
            let cell=lane.cells[i]
            let age=now-Double(clockStep)-cell.nudge-(clockStep%2==1 ? groove.swing/2:0)
            if age<0 {continue}
            let duration=cell.gate ?? (lane.canHold ? lane.design.gate:0)
            if duration-age>0.125 && cell.chance>0 {
                sound.send(.cell,row,Double(i),min(64,duration-age))
            }
            break
        }
    }
    var chord=[Int](), root=0
    var lastTap=[Int:Int]()
    var solo:Int?
    var blendTarget:Int?
    var blendSection:Int { blendTarget ?? (section+1)%4 }
    var revision=0
    var edited=false {
        didSet { revision &+= 1 }
    }
    var lanes:[Lane] {
        get { bank[section] }
        set { bank[section]=newValue }
    }
    // Ignore a stale clock snapshot between issuing a transport reset and
    // the audio thread publishing its first quantum of the new pattern.
    private var generation=0
    private var ready:Bool { playing && Int(synthGeneration(sound.core))==generation }
    var position:Double { ready ? max(0,synthPosition(sound.core)):0 }
    var origin:Int { ready ? Int(synthOrigin(sound.core)):0 }
    var partBar:Int { ready ? Int(synthPartBar(sound.core)):0 }
    var formIndex:Int { ready ? Int(synthFormIndex(sound.core)):groove.order.firstIndex(of:section) ?? -1 }
    var key:Int { (14+groove.transpose)%12 }
    func bars(_ n:Int)->Int {
        let written=groove.bars[n]
        if written>0 { return written }
        return max(1,((bank[n].map(\.length).max() ?? 16)+15)/16)
    }
    var totalBars:Int { groove.order.reduce(0) { $0+bars($1) } }
    func name(_ i:Int) -> String {
        let row=effective(i)
        return row.isNative ? row.patch.label ?? row.instrument(i).name:row.instrument(i).name
    }
    func mapping(_ i:Int)->[Axis] { groove.mappings?[i] ?? axes }
    func assign(_ axis:Axis,dimension:Int,row:Int,all:Bool) {
        var pair=mapping(row)
        if pair[1-dimension]==axis { pair.swapAt(0,1) }
        else { pair[dimension]=axis }
        if all {
            axes=pair
            groove.mappings=nil
        } else {
            var maps=groove.mappings ?? [:]
            maps[row]=pair
            groove.mappings=maps
        }
        edited=true
    }
    func mode(_ i:Int) -> Int { groove.playMode>=2 ? groove.playMode:groove.padModes[i] ?? groove.playMode }
    func degreeShift(_ part:Int)->Int { groove.degrees?[part] ?? 0 }
    func shiftPart(_ part:Int,_ shift:Int) {
        var offsets=groove.degrees ?? [0,0,0,0]
        offsets[part]=min(7,max(-7,shift))
        groove.degrees=offsets
        syncForm()
        edited=true
    }
    func pitch(_ n:Int) -> Int { Int(synthPitch(Int32(scale),Int32(n+degreeShift(section))))+12+groove.transpose }
    func noteName(_ degree:Int,_ lane:Lane,_ i:Int) -> String {
        let type=lane.instrument(i)
        if let kit=lane.patch.kit {return kit.slots[degree%8].name}
        if type == .sample {
            if lane.patch.slices>1 { return "#\(degree%lane.patch.slices+1)" }
            return Self.name(60+Int(synthPitch(Int32(scale),Int32(degree)))-38+lane.patch.tune)
        }
        var n=pitch(degree)
        if type == .kick || type == .piston {
            while n>40 { n-=12 }
            while n<29 { n+=12 }
        } else if type.low { n-=12 }
        return Self.name(max(16,min(107,n+lane.patch.tune)))
    }
    init() { syncBank(); mix() }

    func changeScale(_ i:Int) {
        scale=i
        sound.send(.scale,i,Double(groove.transpose))
        for n in chord { sound.send(.key,10+n,Double(pitch(n)),0.82,0.76,Double(n)/4-1) }
    }
    func launch(_ n:Int) {
        if playing { queued=n==section ? nil:n }
        else { section=n; queued=nil }
        sound.send(.launch,n,playing ? 1:0)
    }
    func setChain(_ on:Bool) { chain=on; sound.send(.chain,on ? 1:0) }
    func syncForm() {
        let order=groove.order.map { Int32($0) }
        let lengths=(0..<4).map { Int32(bars($0)) }
        let degrees=(0..<4).map { Int32(degreeShift($0)) }
        synthSetForm(sound.core,order,Int32(order.count),lengths,degrees)
    }
    func syncGroove() {
        sound.send(.groove,groove.seed,Double(groove.cycle),groove.swing*0.5)
        sound.send(.mix,0,0,groove.echo,groove.feedback)
        sound.send(.scale,scale,Double(groove.transpose))
        sound.send(.solo,solo.map { 1<<$0 } ?? 0)
    }
    func syncBank() {
        generation=(generation+1)%65536
        for n in 0..<4 { for i in 0..<4 { sound.sendLane(bank[n][i],4*n+i) } }
        syncForm()
        syncGroove()
        sound.send(.launch,section)
        sound.send(.chain,chain ? 1:0)
        sound.send(.chord,chord.reduce(0) { $0 | 1<<$1 },Double(root))
        tempo()
    }
    func mix() { sound.setMix(room:room,volume:volume) }
    func tempo() { sound.send(.transport,playing ? 1:0,Double(bpm),scatter,Double(generation)) }
    func effective(_ i:Int) -> Lane {
        if let choice=trial,choice.row==i {
            var lane=lanes[i]
            choice.sound.apply(to:&lane)
            if !playing { lane.voice.muted=false }
            return lane
        }
        return gestures.values.filter { $0.lane==i && $0.generated != nil }
            .max { $0.start<$1.start }?.generated ?? lanes[i]
    }
    func sync(_ i:Int) {
        sound.sendLane(lanes[i],4*section+i)
        let live=trial?.row==i || gestures.values.contains { $0.lane==i && $0.generated != nil }
        if live { sound.sendLane(effective(i),16+i) }
        sound.send(.live,i,live ? 1:0)
    }
    func edit(_ i:Int,_ f:(inout Lane)->Void) {
        let old=bank[section][i].length
        f(&bank[section][i])
        sync(i)
        if old != bank[section][i].length { syncForm() }
        edited=true
    }
    func setSolo(_ i:Int?) {
        solo=i
        sound.send(.solo,i.map { 1<<$0 } ?? 0)
    }
    func load(_ index:Int) {
        releaseAll()
        sound.send(.hush,0)
        sound.send(.transport,0,Double(bpm),scatter)
        section=0; queued=nil; chain=false; solo=nil; blendTarget=nil
        title=nil
        preset=index
        let preset=Self.presets[index]
        for i in Array(clips.keys) { try? install(nil,at:i) }
        bank=preset.variations ?? Self.sections(preset.lanes)
        bpm=preset.tempo
        axes=[.tone,.density]
        groove=preset.groove
        chain=index>=Pieces.first
        root=0
        scale=preset.scale
        scatter=preset.scatter
        room=preset.room
        recording=false
        syncBank()
        mix()
        edited=false
    }
    func play() {
        generation=(generation+1)%65536
        if playing { finishWriting() }
        playing.toggle()
        lastTap.removeAll()
        if !playing { releaseAll(); recording=false; queued=nil; sound.send(.launch,section) }
        tempo()
    }
    func record() {
        if recording { finishWriting() }
        recording.toggle()
        lastTap.removeAll()
        if recording && !playing { play() }
    }
    func update(_ time:Double) {
        synthCollectSamples(sound.core)
        if ready {
            let current=Int(synthSection(sound.core))
            if current != section {
                section=current
                if let t=trial { sync(t.row) }
                if queued==current { queued=nil }
                for id in gestures.keys {
                    if let g=gestures[id] {
                        gestures[id]?.original=lanes[g.lane]
                        gestures[id]?.generated=nil
                        gestures[id]?.written=nil
                        sync(g.lane)
                    }
                }
            }
        }
        updateGestures(time)
    }
    func note(_ i:Int,_ on:Bool) {
        chord.removeAll { $0==i }
        if on {
            chord.append(i)
            sound.send(.key,10+i,Double(pitch(i)),0.82,0.76,Double(i)/4-1)
        } else { sound.send(.release,10+i) }
        root=chord.last ?? root
        sound.send(.chord,chord.reduce(0) { $0|1<<$1 },Double(root))
        revision &+= 1
    }
    func freeze(_ active:Bool) {
        repeating=active
        sound.send(.repeatSlice,active ? 1:0)
    }
    func releaseAll() {
        for i in chord { note(i,false) }
        for id in Array(fingers.keys) { lift(id) }
        gestures.removeAll()
        freeze(false)
        for i in 0..<4 { sync(i) }
    }
    func panic() {
        if playing { play() } else { releaseAll() }
        sound.send(.panic,0)
    }
}
