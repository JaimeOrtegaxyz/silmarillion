import Foundation

struct Bounce {
    let pattern:Pattern
    let bars:Int
    let arrangement:Bool

    var frames:Int { Int(ceil(Double(Sound.rate*240*bars)/Double(pattern.bpm)-1e-8)) }

    private static let tracks=["Mix","01 Q","02 W","03 E","04 R","05 Return"]
    private final class Writer {
        private let handle:FileHandle
        init(_ url:URL,frames:Int) throws {
            try Wave.header(frames).write(to:url)
            handle=try FileHandle(forWritingTo:url)
            try handle.seekToEnd()
        }
        func append(_ values:[Float]) throws {
            try values.withUnsafeBytes { bytes in
                guard let base=bytes.baseAddress else { return }
                try handle.write(contentsOf:Data(bytesNoCopy:UnsafeMutableRawPointer(mutating:base),count:bytes.count,deallocator:.none))
            }
        }
        func rewind() throws { try handle.seek(toOffset:UInt64(Wave.headerBytes)) }
        func finish() throws { try handle.close() }
    }
    private struct Chunk {
        let count:Int
        var channels:[[Float]]
        init(_ s:OpaquePointer,_ frames:Int) {
            count=frames
            var l=[Float](repeating:0,count:frames),r=l
            var bus=[Float](repeating:0,count:10*frames)
            synthRenderBuses(s,&l,&r,&bus,Int32(frames))
            channels=Array(repeating:[Float](repeating:0,count:frames*2),count:6)
            for i in 0..<frames {
                let base=10*i, k=2*i
                channels[0][k]=l[i];channels[0][k+1]=r[i]
                var a=l[i], b=r[i]
                for j in 0..<4 {
                    let offset=base+j*2
                    let x=bus[offset], y=bus[offset+1]
                    channels[j+1][k]=x;channels[j+1][k+1]=y
                    a-=x;b-=y
                }
                // Includes the actual wet signal and master nonlinearity.
                // All five stereo stems therefore null against Mix.wav.
                channels[5][k]=a;channels[5][k+1]=b
            }
        }
        mutating func fold(_ tail:Chunk,at start:Int,total:Int) {
            let fade=max(1,total/4)
            for i in 0..<tail.count {
                let f=Float(min(fade,total-i-start))/Float(fade)
                for channel in 0...1 {
                    let n=2*(start+i)+channel,j=2*i+channel
                    for k in channels.indices { channels[k][n]+=f*tail.channels[k][j] }
                    let v=channels[0][n]
                    if abs(v)>0.95 {
                        let peak=Float(0.95)+0.05*tanhf((abs(v)-0.95)*20)
                        let corrected=v<0 ? -peak:peak
                        channels[5][n]+=corrected-v
                        channels[0][n]=corrected
                    }
                }
            }
        }
    }
    /// Deterministic one-pass render. The tail is wrapped around the start,
    /// leaving every WAV exactly the length of the requested musical phrase.
    func render(into folder:URL,progress:((Double)->Void)?=nil) throws {
        guard (1...256).contains(bars) else { throw MusicError.message("Select between 1 and 256 bars.") }
        let m=Machine()
        try pattern.restore(m)
        try m.sound.enableMemory(seconds:0)
        m.setChain(arrangement)
        if arrangement { m.launch(m.groove.order[0]) }
        m.play()
        let s=m.sound.core
        let size=frames
        let files=try Self.tracks.map { try Writer(folder.appendingPathComponent($0+".wav"),frames:size) }
        let prefix=min(3*Sound.rate,size)
        var head=Chunk(s,prefix)
        for i in files.indices { try files[i].append(head.channels[i]) }
        var cursor=prefix
        var events=[Event]()
        var eventStart=0
        while cursor<size {
            let chunk=Chunk(s,min(size-cursor,8192))
            for i in files.indices { try files[i].append(chunk.channels[i]) }
            cursor+=chunk.count
            if cursor-eventStart>=Sound.rate*20 {
                events+=Event.read(s).filter { $0.frame>=eventStart && $0.frame<cursor }
                eventStart=cursor
            }
            progress?(0.92*Double(cursor)/Double(size))
        }
        events+=Event.read(s).filter { $0.frame>=eventStart && $0.frame<size }
        m.play()
        cursor=0
        while cursor<prefix {
            let tail=Chunk(s,min(8192,prefix-cursor))
            head.fold(tail,at:cursor,total:prefix)
            cursor+=tail.count
        }
        for i in files.indices {
            try files[i].rewind()
            try files[i].append(head.channels[i])
            try files[i].finish()
        }
        let midi=MIDI.file(events:events,bpm:m.bpm,frames:size)
        try midi.write(to:folder.appendingPathComponent("Notes.mid"))
        try pattern.write(folder.appendingPathComponent("Sketch.json"))
        let notes="""
        Silmarillion   /   \(m.bpm) bpm   /   \(bars) bars   /   48 kHz stereo float

        Drag Mix.wav into a project at the indicated tempo, or import 01–05
        together at the same start time. 01–04 are the four pad buses.
        05 carries shared effects and the master processing difference.
        With faders at unity, the five files sum to the mix.

        Notes.mid contains the triggers performed by the sequencer at 960 PPQ.
        Drums use channel 10. Other rows use channels 1–4. Held notes follow
        performed gates. Hit lengths approximate the envelope. Use the
        audio for exact timbre and repeats.

        Open Sketch.json in Silmarillion to edit the source.
        """
        try notes.write(to:folder.appendingPathComponent("Read me.txt"),atomically:true,encoding:.utf8)
        progress?(1)
    }
}
