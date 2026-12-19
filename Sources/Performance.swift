import Foundation

/// Times are absolute sample frames, including retriggers, early notes and
/// tempo changes. The event stream comes from the render thread after rules,
/// probability, swing, muting and live overrides have all been resolved.
struct Event: Codable, Equatable {
    enum Kind:Int,Codable { case strike, keyDown, keyUp, bar, stop, tempo, lift }
    var frame:Int
    var kind:Kind
    let row:Int, instrument:Int, degree:Int, midi:Int, bpm:Int, section:Int
    let velocity:Float, tone:Float, decay:Float
    let chord:[Int]?, sub:Int?
    let gate:Float?, token:UInt32?
    let stack:UInt16?, generated:Bool?, kit:Bool?
    init(_ source:PlayedEvent) {
        frame=Int(source.frame)
        kind=Kind(rawValue:Int(source.kind))!
        row=Int(source.row); instrument=Int(source.instrument)
        degree=Int(source.degree); midi=Int(source.midi)
        bpm=Int(source.bpm); section=Int(source.section)
        velocity=source.velocity; tone=source.tone; decay=source.decay
        chord=source.chordA>0 ? [source.chordA,source.chordB,source.chordC].filter { $0>0 }.map(Int.init):nil
        gate=source.gate>0 ? source.gate:nil
        token=source.token>0 ? source.token:nil
        stack=source.noteMask>0 ? UInt16(truncatingIfNeeded:source.noteMask):nil
        generated=source.generated>0 ? true:nil;kit=source.kit>0 ? true:nil
        sub=source.sub>0 ? Int(source.sub):nil
    }
    var isHit:Bool { kind == .strike || kind == .keyDown }
    var valid:Bool {
        frame>=0 && frame<=Sound.rate*120 && (0..<5).contains(row)
        && Timbre(rawValue:instrument) != nil && (0..<16).contains(degree) && (0...127).contains(midi)
        && (40...240).contains(bpm) && (0...3).contains(section)
        && (stack?.nonzeroBitCount ?? 0)<=3 && (gate ?? 0)>=0 && (gate ?? 0)<=64 && (chord?.count ?? 0)<=3 && (chord?.allSatisfy { (0...127).contains($0) } ?? true)
        && (kind != .strike || row<4) && (0...1).contains(tone) && (0...1).contains(decay) && (0...3).contains(velocity)
    }
    static func carried(_ events:[Event],before:Int)->[Event] {
        var ringing=[Int:Event]()
        for e in events where e.frame<before {
            if e.kind == .keyDown {ringing[e.degree]=e}
            if e.kind == .keyUp {ringing.removeValue(forKey:e.degree)}
            if let token=e.token {
                if e.kind == .strike {ringing[16+Int(token)]=e}
                if e.kind == .lift {ringing.removeValue(forKey:16+Int(token))}
            }
        }
        return ringing.keys.sorted().compactMap { id in
            guard var e=ringing[id] else {return nil}
            e.frame=0;return e
        }
    }
    static func read(_ s:OpaquePointer,limit:Int=Int(EventCapacity))->[Event] {
        let count=min(Int(EventCapacity),limit)
        return [PlayedEvent](unsafeUninitializedCapacity:count) { buffer,length in
            length=Int(synthReadEvents(s,buffer.baseAddress!,Int32(count)))
        }.map { Event($0) }
    }
}

struct TakeInfo: Codable {
    let title:String
    let created:Date
    let frames:Int
    let bpm:Int
    let bars:Int
    let events:[Event]
    var seconds:Double { Double(frames)/Double(Sound.rate) }
    var valid:Bool {
        (1...Sound.rate*110).contains(frames) && (40...240).contains(bpm)
        && (0...17).contains(bars) && events.allSatisfy { $0.valid && $0.frame<=frames }
    }
    var summary:String {
        String(format:"%.1f s   ·   %d bpm",seconds,bpm)
    }
    var constantTempo:Bool { !events.contains { $0.kind == .tempo } }
}

/// Audio only lives in memory while the take is selected. An explicit Catch
/// also creates a small, portable folder with the audio, notes and metadata.
struct Take {
    let info:TakeInfo
    let samples:[Float]
    var frames:Int { info.frames }
    var wav:Data { Wave.data(samples) }

    static func catchRecent(_ m:Machine,bars:Int,title:String,throughNow:Bool=true) throws -> Take {
        let synth=m.sound.core
        let end=Int(synthFrame(synth))
        let oldest=Int(synthOldestFrame(synth))
        let events=Event.read(synth).filter { $0.frame>=oldest && $0.frame<=end }
        guard end>oldest,events.contains(where:{ $0.isHit }) else {
            throw MusicError.message("Play something first. Catch listens only to Silmarillion.")
        }
        // Work back through the most recent uninterrupted transport run.
        // Stops and later solo playing delimit a different idea.
        var markers=[Int](), lastStop:Int?, startAfterStop=false
        for e in events {
            if e.kind == .bar {
                if lastStop != nil { markers=[];lastStop=nil;startAfterStop=false }
                markers.append(e.frame)
            } else if e.kind == .stop {
                lastStop=e.frame
            } else if lastStop != nil && e.isHit { startAfterStop=true }
        }
        if let last=markers.last {
            let bpm=events.last(where:{ $0.frame<=last })?.bpm ?? m.bpm
            let boundary=last+Int((Double(Sound.rate)*240/Double(bpm)).rounded())
            if abs(boundary-(lastStop ?? end))<=2 { markers.append(lastStop ?? end) }
        }
        let barCount=(!startAfterStop && bars>0) ? min(bars,max(0,markers.count-1)):0
        var from:Int,to:Int
        if barCount>0 {
            from=markers[markers.count-1-barCount]
            // Keep the ending too. The last downbeat becomes a trim marker
            // instead of deleting the lick which prompted the capture.
            to=throughNow ? (lastStop ?? end):markers.last!
        } else {
            to=end
            let floor=max(oldest,end-10*Sound.rate)
            let first=events.first { $0.isHit && $0.frame>=floor }?.frame ?? floor
            from=max(floor,min(first-400,end-1024))
        }
        guard to>from && to-from<=Sound.rate*110 else {
            throw MusicError.message("That interval has moved out of memory. Catch fewer bars.")
        }
        var audio=[Float](repeating:0,count:(to-from)*2)
        guard synthReadAudio(synth,UInt64(from),UInt32(to-from),&audio)==1 else {
            throw MusicError.message("The history moved during capture. Try again.")
        }
        guard audio.contains(where:{abs($0)>0.000001}) else {
            throw MusicError.message("Those bars were silent. Try Recent audio to include the current partial bar.")
        }
        let bpm=events.last(where:{ $0.frame<=from })?.bpm ?? events.first?.bpm ?? m.bpm
        let hits=Event.carried(events,before:from)+events.filter { $0.frame>=from && $0.frame<to }.map { e -> Event in
            var shifted=e
            shifted.frame-=from
            return shifted
        }
        let info=TakeInfo(title:title,created:Date(),frames:to-from,bpm:bpm,bars:barCount,events:hits)
        return Take(info:info,samples:audio)
    }
    func clip() throws -> AudioClip {
        guard info.seconds<=30 else { throw MusicError.message("Catch a shorter passage to fit the 30-second pad limit.") }
        return try AudioClip(name:info.title,samples:samples)
    }
    func save(in directory:URL) throws {
        try Wave.data(samples).write(to:directory.appendingPathComponent("Take.wav"),options:.atomic)
        try MIDI.file(events:info.events,bpm:info.bpm,frames:frames).write(to:directory.appendingPathComponent("Take.mid"),options:.atomic)
        try JSONEncoder().encode(info).write(to:directory.appendingPathComponent("Events.json"),options:.atomic)
    }
    static func read(from directory:URL) throws -> Take {
        let info=try JSONDecoder().decode(TakeInfo.self,from:Data(contentsOf:directory.appendingPathComponent("Events.json")))
        guard info.valid else { throw CocoaError(.fileReadCorruptFile) }
        let data=try Data(contentsOf:directory.appendingPathComponent("Take.wav"),options:.mappedIfSafe)
        guard data.count==Wave.headerBytes+info.frames*8 && data.prefix(Wave.headerBytes)==Wave.header(info.frames) else { throw CocoaError(.fileReadCorruptFile) }
        var samples=[Float](repeating:0,count:info.frames*2)
        _=samples.withUnsafeMutableBytes { data.copyBytes(to:$0,from:Wave.headerBytes..<data.count) }
        guard samples.allSatisfy({$0.isFinite && abs($0)<=1}) else { throw CocoaError(.fileReadCorruptFile) }
        return Take(info:info,samples:samples)
    }

    /// A printed bar is editable. Same-cell flurries become a roll. The
    /// original performance remains intact in Take.wav and Take.mid.
    func printRows(from source:[Lane],swing:Double,tailBars:Int=4) -> [Lane] {
        let width=Double(Sound.rate)*15/Double(info.bpm)
        let length=min(64,max(1,min(tailBars*16,Int((Double(frames)/width).rounded()))))
        let offset=length==64 ? max(0,frames-Int((Double(length)*width).rounded())):0
        var result=source
        for k in 0..<4 {
            result[k].clear()
            result[k].length=length
            result[k].voice.rule=0
            result[k].voice.muted=false
            result[k].patch.pinned=true
        }
        var last=[Int:Int](),lifts=[UInt32:Int]()
        for e in info.events where e.kind == .lift {if let token=e.token {lifts[token]=e.frame}}
        for e in info.events where e.kind == .strike && e.generated != true && e.row<4 && e.frame>=offset {
            let k=e.row, type=Timbre(rawValue:e.instrument)!
            let pos=Double(e.frame-offset)/width
            let baseIndex=max(0,min(length-1,Int(pos.rounded())))
            let index=e.sub==nil ? baseIndex:last[k] ?? baseIndex
            last[k]=index
            if result[k].has(index) {
                let keys=result[k].cells[index].degrees
                if type.native && !keys.contains(e.degree) && keys.count<4 {
                    result[k].cells[index].setNotes(keys+[e.degree])
                } else if keys.first==e.degree || !type.native {
                    result[k].cells[index].rolls=min(8,result[k].cells[index].rolls+1)
                }
                continue
            }
            result[k].set(index,true)
            if e.kit != true {
                if result[k].patch.sound != type {
                    result[k].patch.label=nil
                    result[k].patch.sound=type
                }
                result[k].patch.kit=nil
            }
            let span=e.token.map { max(0.125,min(64,Double((lifts[$0] ?? frames)-e.frame)/width)) }
            let base=Double(index)+(index%2==1 ? swing/2:0)
            result[k].cells[index]=Cell(note:e.degree,velocity:min(1.2,max(0.01,Double(e.velocity))),
                tone:e.kit==true ? nil:Double(e.tone),decay:e.kit==true ? nil:Double(e.decay),
                nudge:max(-0.45,min(0.45,pos-base)),gate:span,stack:e.stack)
        }
        return result
    }
}

extension Take {
    var boundaries:[Int] {
        [0]+info.events.filter { $0.kind == .bar && $0.frame>0 && $0.frame<frames }.map(\.frame)+[frames]
    }
    func cropped(_ range:Range<Int>?) -> Take {
        guard let r=range, r.lowerBound>=0, r.upperBound<=frames, r.count>=64,
              r.count<frames else { return self }
        let tempo=info.events.last { $0.frame<=r.lowerBound }?.bpm ?? info.bpm
        let marks=boundaries
        var count=0
        if info.bars>0,let start=marks.firstIndex(of:r.lowerBound),let end=marks.firstIndex(of:r.upperBound) {
            count=min(16,end-start)
        }
        let events=Event.carried(info.events,before:r.lowerBound)+info.events.filter { r.contains($0.frame) }.map { old -> Event in
            var e=old;e.frame-=r.lowerBound;return e
        }
        let part=TakeInfo(title:info.title+" cut",created:info.created,frames:r.count,bpm:tempo,bars:count,events:events)
        return Take(info:part,samples:Array(samples[r.lowerBound*2..<r.upperBound*2]))
    }
}
