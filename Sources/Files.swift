import Foundation

extension Data {
    mutating func bytes(_ value:String) { append(contentsOf:value.utf8) }
    mutating func le<T:FixedWidthInteger>(_ value:T) {
        var v=value.littleEndian
        Swift.withUnsafeBytes(of:&v) { append(contentsOf:$0) }
    }
    mutating func be<T:FixedWidthInteger>(_ value:T) {
        var v=value.bigEndian
        Swift.withUnsafeBytes(of:&v) { append(contentsOf:$0) }
    }
    mutating func delta(_ n:Int) {
        var x=Swift.max(0,n), items=[UInt8(x&127)]
        while x>127 { x>>=7; items.append(UInt8(x&127)|128) }
        append(contentsOf:items.reversed())
    }
}

enum Wave {
    static let headerBytes=56
    static func header(_ frames:Int)->Data {
        var d=Data()
        d.bytes("RIFF"); d.le(UInt32(frames*8+headerBytes-8)); d.bytes("WAVE")
        d.bytes("fmt "); d.le(UInt32(16)); d.le(UInt16(3)); d.le(UInt16(2))
        d.le(UInt32(Sound.rate)); d.le(UInt32(Sound.rate*8)); d.le(UInt16(8)); d.le(UInt16(32))
        d.bytes("fact"); d.le(UInt32(4)); d.le(UInt32(frames))
        d.bytes("data"); d.le(UInt32(frames*8))
        return d
    }
    static func data(_ audio:[Float])->Data {
        var data=header(audio.count/2)
        audio.withUnsafeBytes { data.append(contentsOf:$0) }
        return data
    }
}

enum MIDI {
    private struct Message {
        let tick:Int
        let order:Int
        let bytes:[UInt8]
    }
    static func file(events:[Event],bpm:Int,frames:Int)->Data {
        // Standard MIDI file, type 1. Each physical row has its own track.
        // Use drum-map notes for drum models, sounding note for pitched models.
        var rows=Array(repeating:[Message](),count:6)
        var names=["Silmarillion","Q","W","E","R","Keys"]
        let ppq=960
        var time=0.0, last=0, tempo=bpm
        func tick(_ frame:Int) -> Int {
            Int((time+Double(frame-last)*Double(ppq*tempo)/Double(60*Sound.rate)).rounded())
        }
        func tempoMessage(_ n:Int)->[UInt8] {
            let u=Int((60_000_000/Double(n)).rounded())
            return [255,81,3,UInt8(u>>16),UInt8((u>>8)&255),UInt8(u&255)]
        }
        rows[0].append(Message(tick:0,order:0,bytes:tempoMessage(bpm)))
        rows[0].append(Message(tick:0,order:1,bytes:[255,88,4,4,2,24,8]))
        var open=[Int:(Int,Int)]()
        var previous=[Int:Int]()
        var previousOnset=[Int:Int]()
        var gated=[UInt32:[(track:Int,position:Int,begin:Int)]]()
        for e in events where e.frame<frames {
            let t=tick(e.frame)
            if e.kind == .tempo {
                time=Double(t); last=e.frame; tempo=e.bpm
                rows[0].append(Message(tick:t,order:2,bytes:tempoMessage(tempo)))
                continue
            }
            if e.kind == .keyUp {
                if let (key,begin)=open.removeValue(forKey:e.degree) {
                    rows[5].append(Message(tick:max(begin+1,t),order:0,bytes:[0x84,UInt8(key),0]))
                }
                continue
            }
            if e.kind == .lift,let token=e.token {
                for (track,position,begin) in gated.removeValue(forKey:token) ?? [] {
                    let off=rows[track][position]
                    rows[track][position]=Message(tick:min(off.tick,max(begin+1,t)),order:0,bytes:off.bytes)
                }
                continue
            }
            guard e.isHit else { continue }
            let track=e.row+1
            let mapped=e.row<4 ? Timbre(rawValue:e.instrument)?.drum:nil
            let drum=mapped != nil
            let primary=mapped ?? e.midi
            let channel=drum ? 9:e.row
            let velocity=UInt8(max(1,min(127,Int((Double(e.velocity)*107).rounded()))))
            if e.row<4 && names[track].count==1 { names[track]+=" "+Timbre.allCases[e.instrument].name }
            let notes=[primary]+(e.chord ?? [])
            for note in notes {
                if e.kind == .keyDown {
                    if let (key,begin)=open[e.degree] {
                        if begin==t && key==note {continue}
                        rows[5].append(Message(tick:max(begin+1,t),order:0,bytes:[0x84,UInt8(key),0]))
                    }
                    open[e.degree]=(note,t)
                } else {
                    let number=(channel*128+note)*8+track
                    if previousOnset[number]==t { continue }
                    previousOnset[number]=t
                    if let position=previous[number], rows[track][position].tick>t {
                        let old=rows[track][position]
                        rows[track][position]=Message(tick:t,order:0,bytes:old.bytes)
                    }
                    let duration=drum ? 72:Int(80+Double(e.decay)*(e.instrument==Timbre.cloud.rawValue ? 1450:640))
                    previous[number]=rows[track].count
                    if let token=e.token {
                        gated[token,default:[]].append((track,rows[track].count,t))
                    }
                    rows[track].append(Message(tick:e.token == nil ? t+duration:Int.max,order:0,bytes:[0x80|UInt8(channel),UInt8(note),0]))
                }
                rows[track].append(Message(tick:t,order:1,bytes:[0x90|UInt8(channel),UInt8(note),velocity]))
            }
        }
        let end=max(1,tick(frames))
        for (_,note) in open { rows[5].append(Message(tick:end,order:0,bytes:[0x84,UInt8(note.0),0])) }
        var file=Data()
        file.bytes("MThd"); file.be(UInt32(6)); file.be(UInt16(1)); file.be(UInt16(rows.count)); file.be(UInt16(ppq))
        for i in rows.indices {
            var track=Data([0,255,3])
            track.delta(names[i].utf8.count); track.bytes(names[i])
            var cursor=0
            let sequence=rows[i].map { e -> Message in
                let limit=(e.bytes.first ?? 0)&240==144 ? end-1:end
                return Message(tick:min(limit,e.tick),order:e.order,bytes:e.bytes)
            }
            for e in sequence.sorted(by:{ $0.tick==$1.tick ? $0.order<$1.order:$0.tick<$1.tick }) {
                let t=e.tick
                track.delta(t-cursor); track.append(contentsOf:e.bytes)
                cursor=t
            }
            track.delta(end-cursor); track.append(contentsOf:[255,47,0])
            file.bytes("MTrk"); file.be(UInt32(track.count)); file.append(track)
        }
        return file
    }
}

/// The destination appears only when every file is ready. Never replace an
/// existing sketch or a user's export made in a different window.
func makeFolder(at base:URL,name:String,_ work:(URL)throws->Void) throws -> URL {
    guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else {
        throw CocoaError(.fileWriteInvalidFileName)
    }
    let fm=FileManager.default
    try fm.createDirectory(at:base,withIntermediateDirectories:true)
    let stage=base.appendingPathComponent(".render-"+UUID().uuidString)
    try fm.createDirectory(at:stage,withIntermediateDirectories:false)
    do {
        try work(stage)
        var dest=base.appendingPathComponent(name)
        var n=2
        while fm.fileExists(atPath:dest.path) {
            dest=base.appendingPathComponent(name+" \(n)")
            n+=1
        }
        try fm.moveItem(at:stage,to:dest)
        return dest
    } catch {
        try? fm.removeItem(at:stage)
        throw error
    }
}
