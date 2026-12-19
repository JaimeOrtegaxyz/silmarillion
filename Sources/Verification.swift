import Foundation
import AVFoundation

private func block(_ m:Machine,_ n:Int)->[Float] {
    let core=m.sound.core
    var left=Array(repeating:Float(0),count:n),right=left
    synthRender(core,&left,&right,Int32(n))
    var pcm=Array(repeating:Float(0),count:n*2)
    for j in 0..<n {
        precondition(left[j].isFinite && right[j].isFinite && abs(left[j])<1 && abs(right[j])<1)
        pcm[j*2]=left[j];pcm[j*2+1]=right[j]
    }
    precondition(synthDrops(core)==0)
    return pcm
}
private func sequence(_ m:Machine,_ frames:Int,_ size:Int)->[Float] {
    var audio=[Float]()
    for index in stride(from:0,to:frames,by:size) {
        audio+=block(m,min(frames-index,size))
    }
    return audio
}

func performanceTests() throws {
    let fm=FileManager.default
    let folder=URL(fileURLWithPath:"build/Tests")
    try fm.createDirectory(at:folder,withIntermediateDirectories:true)
    let m=Machine()
    m.load(4)
    m.bpm=120
    try m.sound.enableMemory(seconds:12)
    m.play()
    var audio=sequence(m,96200,512)
    m.note(5,true)
    audio+=sequence(m,32000,257)
    m.note(5,false)
    m.freeze(true)
    audio+=sequence(m,8000,512)
    m.freeze(false)
    m.start("tap",0,0.3,0.4,0); m.end("tap")
    audio+=sequence(m,70000,256)
    let take=try Take.catchRecent(m,bars:2,title:"Round trip",throughNow:false)
    let latest=try Take.catchRecent(m,bars:2,title:"Most recent")
    precondition(latest.samples==audio)
    precondition(latest.cropped(0..<192000).samples==take.samples)
    precondition(take.info.bars==2 && take.frames==192000)
    precondition(take.samples.elementsEqual(audio.prefix(2*take.frames)))
    precondition(take.info.events.contains { $0.kind == .keyDown && $0.degree==5 })
    try take.save(in:folder)
    let reopened=try Take.read(from:folder)
    precondition(reopened.samples==take.samples && reopened.info.events==take.info.events)
    let file=try AudioClip(url:folder.appendingPathComponent("Take.wav"))
    precondition(file.samples==take.samples)
    let printed=take.printRows(from:m.lanes,swing:m.groove.swing)
    precondition(printed.count==4 && printed.allSatisfy { $0.valid && $0.length==32 })
    m.play()
    m.load(3)
    try m.use(file,on:2)
    m.edit(2) {
        $0.patch.slices=8; $0.patch.reverse=true
        $0.length=64; $0.set(0,true);$0.set(63,true)
        $0.cells[63]=Cell(note:7,velocity:0.77,tone:0.36,decay:0.5,nudge:-0.2,chance:1,rolls:3)
    }
    m.groove.order=[0,0,1,2,3,1]
    m.groove.bars=[4,2,2,1]
    m.syncForm()
    let saved=Pattern(m)
    try saved.write(folder.appendingPathComponent("Round trip.json"))
    let new=Machine()
    try Pattern.read(folder.appendingPathComponent("Round trip.json")).restore(new)
    precondition(new.bank==m.bank && new.groove==m.groove && new.clips[2]?.samples==file.samples)
    precondition(new.lanes[2].count==2 && new.lanes[2].has(63))
    new.play()
    let processed=block(new,12000)
    precondition(processed.contains { abs($0)>0.05 })
    let free=Machine()
    try free.sound.enableMemory(seconds:12)
    free.note(4,true)
    _=block(free,9120)
    free.note(4,false)
    _=block(free,24000)
    let freeTake=try Take.catchRecent(free,bars:2,title:"Free")
    precondition(freeTake.info.bars==0 && freeTake.info.events.contains { $0.kind == .keyUp })
    print("Exact retrospective capture, free take, WAV reimport, 64-step locks, sample slicing and save/reopen passed.")
}

func timingTests() throws {
    let m=Machine()
    m.load(3)
    m.bpm=120; m.scatter=0
    m.groove.swing=0.4
    m.syncGroove()
    m.edit(0) {
        $0.bits=0x0f
        $0.cells[1].nudge = -0.1
        $0.cells[2].nudge = -0.25
        $0.cells[3].rolls = 3
    }
    try m.sound.enableMemory(seconds:0)
    m.play()
    _=sequence(m,24000,173)
    let frames=Event.read(m.sound.core).filter { $0.kind == .strike }.map(\.frame)
    // At 120 bpm a sixteenth is 6000 samples. Allow one sample for Float locks.
    let expected=[0,6600,10500,19200,20800,22400]
    precondition(frames.count==expected.count && zip(frames,expected).allSatisfy { abs($0-$1)<=1 })
    let n=Machine(), k=Machine()
    n.load(7); k.load(7)
    n.play();k.play()
    let a=sequence(n,192000,127)
    let b=sequence(k,192000,4096)
    precondition(a==b)
    let f=Machine();f.load(7);f.groove.seed+=1;f.syncGroove();f.play()
    let c=sequence(f,192000,127)
    precondition(!c.elementsEqual(b))
    let arrangement=Machine()
    arrangement.load(4)
    arrangement.groove.order=[0,0,2,1]
    arrangement.groove.bars=[1,1,2,1]
    arrangement.syncForm()
    arrangement.bpm=120
    arrangement.setChain(true)
    arrangement.play()
    _=block(arrangement,96001)
    precondition(arrangement.formIndex==1 && synthSection(arrangement.sound.core)==0)
    _=block(arrangement,96000)
    precondition(arrangement.formIndex==2 && synthSection(arrangement.sound.core)==2)
    _=block(arrangement,96000)
    precondition(arrangement.partBar==1 && synthSection(arrangement.sound.core)==2)
    print("Swing, early onset, triplets, exact seed replay across buffer sizes and custom section order passed.")
}

func gestureTests() {
    let m=Machine()
    m.load(4)
    m.groove.playMode=2
    precondition(m.mode(2)==2 && m.mode(3)==2)
    let old=m.lanes
    m.start("first",0,0.5,0.5,0)
    m.start("second",2,0.25,1,0.05)
    m.move("second",0,1,absolute:0.125)
    m.update(0.3)
    let borrowed=m.effective(2)
    precondition(borrowed.bits==old[0].bits | (old[0].bits<<16))
    m.end("first")
    precondition(m.effective(2)==old[2])
    m.end("second")
    m.play()
    m.load(3)
    m.bpm=120
    m.record()
    m.start("r",1,0.1,1,0)
    _=block(m,12000)
    m.update(0.26)
    for i in 3...10 {
        m.move("r",Double(i)/10,1)
        _=block(m,6000)
        m.update(Double(i)/8)
    }
    m.end("r")
    let row=m.lanes[1]
    precondition(row.cells[5].tone==0.5 && row.cells[9].tone==0.9 && !row.has(11))
    m.groove.padModes[2]=1
    m.start("notes",2,0.01,0.9,2)
    for i in 1..<5 {
        _=block(m,6000)
        m.move("notes",Double(i)/8+0.01,0.7)
    }
    m.end("notes")
    precondition(m.lanes[2].cells.compactMap(\.note)==[0,1,2,3,4])
    for length in 1...64 {
        var l=Lane(bits:0,length:length,tone:0.5)
        l.distribute(length,origin:0)
        precondition(l.count==length)
        l.cells[0].note=3;l.rotate(-1)
        precondition(l.cells[length-1].note==3)
    }
    print("Two-finger borrowing, note slides, gesture writing and rotation through step 64 passed.")
}

/// Runs an actual hardware-backed AVAudioEngine with only this engine's mixer
/// muted. No system volume changes and no input devices.
func liveAudioCheck() throws {
    let m=Machine()
    m.load(13)
    m.setChain(true)
    try m.sound.start(muted:true)
    defer { m.sound.stop() }
    m.play()
    let start=ProcessInfo.processInfo.systemUptime
    let end=start+5.2
    var n=0
    repeat {
        let now=ProcessInfo.processInfo.systemUptime
        if n%29==0 {
            m.start("move",1,0.51,0.92,now)
            m.start("kit",0,0.22,0.71,now)
            m.note(n%8,true)
        }
        if n%29==27 { m.releaseAll() }
        if n==42 { m.launch(2) }
        m.move("move",abs(sin(now*1.35)),0.5+0.46*cos(now*3))
        m.move("kit",abs(cos(now*2.7)),0.55+0.29*sin(now*5))
        m.update(now)
        if n%40==33 { m.freeze(true) }
        if n%40==37 { m.freeze(false) }
        n+=1
        RunLoop.current.run(until:Date(timeIntervalSinceNow:1.0/60))
    } while ProcessInfo.processInfo.systemUptime<end
    let current=Int(synthFrame(m.sound.core))
    let count=Int(synthDrops(m.sound.core))
    let hits=Event.read(m.sound.core).filter(\.isHit).count
    let take=try Take.catchRecent(m,bars:1,title:"Live test")
    guard current>Sound.rate*4 && count==0 && hits>10 && take.frames>Sound.rate else {
        throw MusicError.message("Live renderer stalled at \(current) frames, \(count) queue drops, \(hits) hits.")
    }
    print("Live, app mixer muted:",current,"frames,",hits,"note events,",count,"dropped edits.",take.frames,"samples recovered.")
}

func interchangeTests() throws {
    let folder=URL(fileURLWithPath:"build/Tests")
    let format=AVAudioFormat(standardFormatWithSampleRate:44100,channels:1)!
    let url=folder.appendingPathComponent("Mono.wav")
    do {
        let file=try AVAudioFile(forWriting:url,settings:format.settings.merging([AVLinearPCMIsNonInterleaved:false]) { _,v in v })
        let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:44100)!
        buffer.frameLength=44100
        let p=buffer.floatChannelData![0]
        for i in 0..<44100 { p[i]=0.5*sin(2*Float.pi*110*Float(i)/44100) }
        try file.write(from:buffer)
    }
    let converted=try AudioClip(url:url)
    precondition(abs(converted.frames-48000)<8)
    for i in 0..<converted.frames { precondition(converted.samples[2*i]==converted.samples[2*i+1]) }
    let m=Machine()
    m.load(3)
    m.bpm=120
    try m.sound.enableMemory(seconds:6)
    try m.use(converted,on:1)
    m.chop(1,bars:2)
    m.groove.order=[0,2,0,3]
    m.syncForm()
    m.play()
    _=sequence(m,192000,192)
    let hits=Event.read(m.sound.core).filter { $0.kind == .strike }
    precondition(hits.count==16)
    for (n,event) in hits.enumerated() {
        precondition(event.degree==n && event.frame==n*12000)
    }
    let sample=try Take.catchRecent(m,bars:2,title:"Mono break")
    precondition(sample.frames==192000)
    m.play()
    m.load(4)
    let snap=Pattern(m)
    let bytes=try JSONEncoder().encode(snap)
    var json=try JSONSerialization.jsonObject(with:bytes) as! [String:Any]
    json["version"]=2
    for key in ["clips","groove","title"] { json.removeValue(forKey:key) }
    let older=try JSONDecoder().decode(Pattern.self,from:JSONSerialization.data(withJSONObject:json))
    try older.restore(m)
    precondition(m.lanes==snap.lanes)
    json["scale"]=444
    let bad=try JSONDecoder().decode(Pattern.self,from:JSONSerialization.data(withJSONObject:json))
    do {
        try bad.restore(m)
        preconditionFailure("Invalid tuning accepted")
    } catch { precondition(m.lanes==snap.lanes) }
    print("44.1 kHz mono import, varispeed, 16 aligned slices, old files and invalid project rejection passed.")
}

func studioTests() throws {
    let fm=FileManager.default
    let dir=URL(fileURLWithPath:"build/Tests/Studio-"+UUID().uuidString)
    try fm.createDirectory(at:dir,withIntermediateDirectories:true)
    defer {try? fm.removeItem(at:dir)}
    precondition(Sound.reels?.length==Int(ReelCount*ReelFrames*2))
    precondition(Timbre.allCases.count==Int(SoundCount) && Timbre.sample.rawValue==8)
    precondition(Bank.factory.filter { $0.model.native }.count==64 && Bank.factory.allSatisfy(\.valid))
    precondition(Kit.factory.count==6 && Kit.factory.allSatisfy(\.valid))
    precondition(Phrase.library.count==36 && Phrase.library.allSatisfy(\.valid))
    let library=dir.appendingPathComponent("Sounds.json")
    let phrases=dir.appendingPathComponent("Phrases.json")
    let m=Machine()
    m.load(Pieces.first)
    let saved=m.lanes.enumerated().map { SoundPatch.capture($0.element,row:$0.offset,name:"Test \($0.offset)") }
    try Bank.write(saved,library)
    let savedCopy=try Bank.read(library)
    precondition(savedCopy==saved)
    let lines=m.lanes.map { Phrase("Notes",$0) }
    try Phrase.write(lines,phrases)
    let copies=try Phrase.read(phrases)
    precondition(copies==lines)
    for raw in Phrase.library+copies {
        var l=m.lanes[2]
        let original=l
        for density in [-1.0,-0.4,0,0.45,1] {
            for variation in [0.0,0.7,1.0] {
                let a=raw.variation(density:density,turn:variation,seed:762)
                precondition(a.valid && a.events[raw.events.keys.min()!] != nil)
                precondition(a==raw.variation(density:density,turn:variation,seed:762))
                a.apply(to:&l)
                precondition(l.valid && l.patch==original.patch && l.voice==original.voice)
            }
        }
        precondition(raw==raw.variation(density:0,turn:0,seed:762))
    }
    print("64 voices, 6 kits, 36 phrases, reversible variation and independent library round-trips passed.")
    for i in Pieces.first..<Machine.presets.count {
        let a=Machine(),b=Machine()
        a.load(i)
        let data=try JSONEncoder().encode(Pattern(a))
        let copy=try JSONDecoder().decode(Pattern.self,from:data)
        try copy.restore(b)
        precondition(a.bank==b.bank && a.groove==b.groove && a.chain && b.chain)
        try a.sound.enableMemory(seconds:0)
        try b.sound.enableMemory(seconds:0)
        a.play();b.play()
        let first=sequence(a,98409,127),second=sequence(b,98409,2048)
        precondition(first==second && first.contains {abs($0)>0.05})
        let left=Event.read(a.sound.core),right=Event.read(b.sound.core)
        precondition(!left.isEmpty && left.allSatisfy(\.valid) && left==right)
        if i==Pieces.first {
            let kit=left.filter {$0.row==0 && $0.frame==0 && $0.isHit}
            precondition(kit.count==1 && kit[0].instrument==9 && kit[0].kit==true)
            let stacked=left.filter {$0.row==0 && $0.degree==1 && $0.isHit}
            precondition(stacked.contains { a in left.contains {$0.row==0 && $0.isHit && $0.frame==a.frame && $0.degree==2} })
            precondition(left.contains {$0.chord?.count==2 && $0.gate==2.5 && $0.stack != nil})
        }
    }
    print("New scores are sample-identical with different buffer sizes and after save/reload. Chords and simultaneous kit voices passed.")
    let keys=Machine()
    keys.load(3);keys.bpm=120;keys.room=0;keys.scale=4
    keys.groove.padModes=[1:1]
    keys.edit(1) { l in
        Bank.find("Louvre").apply(to:&l)
        l.design.harmony = .single;l.design.attack=0.03;l.voice.tail=0.2
    }
    keys.syncBank();keys.mix()
    try keys.sound.enableMemory(seconds:12)
    keys.start("a",1,0.1,0.24,0)
    _=block(keys,12000)
    keys.start("b",1,0.54,0.79,0.25)
    keys.move("a",0.1,0.86)
    let sustained=block(keys,94800)
    precondition(sustained.suffix(3000).contains {abs($0)>0.03})
    keys.end("a")
    let another=block(keys,15600)
    precondition(another.suffix(3000).contains {abs($0)>0.03})
    keys.end("b")
    let silent=block(keys,87000)
    precondition(silent.suffix(3000).allSatisfy {abs($0)<0.00001})
    let events=Event.read(keys.sound.core)
    let on=events.filter {$0.kind == .strike},off=events.filter {$0.kind == .lift}
    precondition(on.count==2 && off.count==2)
    precondition(on[0].token==off[0].token && on[1].token==off[1].token && off[0].frame==106800)
    let recording=try Take.catchRecent(keys,bars:0,title:"Fingers")
    let sliced=recording.cropped(24000..<120000)
    precondition(sliced.info.events.filter { $0.frame==0 && $0.isHit }.count==2)
    try recording.save(in:dir)
    let back=try Take.read(from:dir)
    precondition(back.info.events==recording.info.events)
    keys.record()
    _=block(keys,100)
    keys.start("x",1,0.15,0.36,6)
    keys.start("y",1,0.42,0.5,6)
    _=block(keys,12000)
    keys.move("x",0.15,0.85)
    _=block(keys,6000)
    keys.end("x");keys.end("y")
    let written=keys.lanes[1]
    precondition(written.cells[0].degrees==[1,3] && written.cells[0].gate==3)
    precondition(written.curve(.tone)[2]>0.4 && written.valid)
    keys.play()
    _=block(keys,600)
    print("Independent fingers with transport stopped, release timing, sliced holds, recorded gates and live tone curves passed.")
    let bed=Machine()
    bed.load(10);bed.bpm=120;bed.tempo()
    try bed.sound.enableMemory(seconds:0)
    bed.play()
    _=block(bed,30000)
    let kept=bed.lanes[1]
    bed.auditionSound(.patch(Bank.find("Vespers")),row:1)
    _=block(bed,360)
    let resumed=Event.read(bed.sound.core).last { $0.kind == .strike && $0.row==1 }
    precondition(resumed?.instrument==Int(Choir) && abs((resumed?.gate ?? 0)-24)<0.001)
    bed.auditionSound(nil,row:1)
    _=block(bed,360)
    precondition(bed.lanes[1]==kept && bed.trial==nil)
    let restoredChord=Event.read(bed.sound.core).last { $0.kind == .strike && $0.row==1 }
    precondition(restoredChord?.instrument==Int(Veil) && restoredChord?.chord?.count==3)
    print("Mid-chord voice comparisons retain the remaining gate and restore the original voicing.")

    let bounce=Machine()
    bounce.load(3)
    try bounce.sound.enableMemory(seconds:0)
    bounce.edit(0) {Bank.find("Rivet").apply(to:&$0)}
    bounce.tap(0,degree:2,tone:0.62,force:1)
    _=block(bounce,92000)
    let hits=Event.read(bounce.sound.core).filter(\.isHit)
    let gaps=zip(hits.dropFirst(),hits).map { $0.frame-$1.frame }
    precondition(hits.count>4 && gaps.first!>gaps.last! && hits.last!.velocity<hits.first!.velocity)
    precondition(hits.dropFirst().allSatisfy { $0.generated==true })
    var moving=m.lanes[1]
    moving.length=16;moving.motion=nil
    moving.point(.pan,4,-1);moving.point(.pan,12,1)
    let curve=moving.curve(.pan)
    precondition(curve[0]==0 && curve[8]==0 && curve[4] == -1 && curve[12]==1)
    moving.rotate(2)
    precondition(moving.curve(.pan)[6] == -1)
    moving.repeatTo(32)
    precondition(moving.curve(.pan)[22] == -1)
    print("Accelerating impacts and continuous motion through rests, rotations and loop boundaries passed.")

    // Recovery rehearsal is performed exclusively in a private test directory.
    let old=Machine();old.load(4)
    var source=try JSONSerialization.jsonObject(with:JSONEncoder().encode(Pattern(old))) as! [String:Any]
    source["version"]=3
    let draft=try JSONSerialization.data(withJSONObject:source)
    let storage=Recovery(folder:dir)
    try draft.write(to:storage.url)
    let migrated=Machine()
    let previous=try storage.introduce(migrated)
    precondition(previous?.preset==4 && migrated.preset==Pieces.first)
    storage.update(migrated,time:44,finish:true)
    let backup=try Data(contentsOf:storage.previousURL),untouched=try Data(contentsOf:storage.url)
    precondition(backup==draft && untouched==draft)
    migrated.edit(0){$0.voice.gain=0.38}
    storage.update(migrated,time:48,finish:true)
    let restored=Machine()
    let fresh=try Recovery(folder:dir).introduce(restored)
    let backupAfter=try Data(contentsOf:storage.previousURL)
    precondition(fresh==nil && restored.bank==migrated.bank && backupAfter==draft)
    print("v3 recovery preserved byte-for-byte. v4 resumes the new sketch after an edit.")
}
