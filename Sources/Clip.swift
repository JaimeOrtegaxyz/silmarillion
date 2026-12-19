import AVFoundation

/// A self-contained stereo sample. Immutable audio storage is shared by undo
/// snapshots. Native-endian IEEE floats are little-endian on supported Macs.
final class AudioClip: Codable {
    static let limit=30*Sound.rate
    let name:String
    let samples:[Float]
    let peaks:[CGPoint]
    var frames:Int { samples.count/2 }
    var seconds:Double { Double(frames)/Double(Sound.rate) }

    init(name:String, samples:[Float]) throws {
        guard samples.count>=128 && samples.count<=2*Self.limit && samples.count%2==0,
              samples.allSatisfy({ $0.isFinite && abs($0)<=16 }) else {
            throw MusicError.message("Choose a valid audio clip between 64 frames and 30 seconds.")
        }
        self.name=String(name.prefix(128))
        self.samples=samples
        var peaks=[CGPoint]()
        for n in 0..<640 {
            let a=n*(samples.count/2)/640
            let b=max(a+1,(n+1)*(samples.count/2)/640)
            var lo:Float=0,hi:Float=0
            for i in (a*2)..<(b*2) { lo=min(lo,samples[i]);hi=max(hi,samples[i]) }
            peaks.append(CGPoint(x:Double(max(-1,lo)),y:Double(min(1,hi))))
        }
        self.peaks=peaks
    }
    enum CodingKeys:String,CodingKey {case name,stereo48k}
    required convenience init(from decoder:Decoder) throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        let pcm=try c.decode(Data.self,forKey:.stereo48k)
        guard pcm.count%8==0 && pcm.count>=512 && pcm.count<=Self.limit*8 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var values=[Float](repeating:0,count:pcm.count/4)
        _=values.withUnsafeMutableBytes { pcm.copyBytes(to:$0) }
        try self.init(name:c.decode(String.self,forKey:.name),samples:values)
    }
    func encode(to encoder:Encoder) throws {
        var c=encoder.container(keyedBy:CodingKeys.self)
        try c.encode(name,forKey:.name)
        try c.encode(samples.withUnsafeBytes { Data($0) },forKey:.stereo48k)
    }
    convenience init(url:URL) throws {
        let file=try AVAudioFile(forReading:url,commonFormat:.pcmFormatFloat32,interleaved:false)
        let source=file.processingFormat
        guard source.sampleRate>0, source.sampleRate<=384000, file.length>0, source.channelCount<=2 else {
            throw MusicError.message("Choose a mono or stereo audio file.")
        }
        let seconds=Double(file.length)/source.sampleRate
        guard seconds<=30.01 else {
            throw MusicError.message("This file is longer than 30 seconds. Choose a one-shot or a shorter loop.")
        }
        // AVAudioFile may return fewer frames than its advertised length,
        // including a final short packet on PCM files. Keep reading until EOF.
        let length=AVAudioFrameCount(file.length)
        guard let input=AVAudioPCMBuffer(pcmFormat:source,frameCapacity:length),
              let batch=AVAudioPCMBuffer(pcmFormat:source,frameCapacity:4096),
              let dst=input.floatChannelData,let src=batch.floatChannelData else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var read:AVAudioFrameCount=0
        while read<length && file.framePosition<file.length {
            let count=min(batch.frameCapacity,length-read,AVAudioFrameCount(file.length-file.framePosition))
            try file.read(into:batch,frameCount:count)
            if batch.frameLength==0 { break }
            for k in 0..<Int(source.channelCount) {
                (dst[k]+Int(read)).update(from:src[k],count:Int(batch.frameLength))
            }
            read+=batch.frameLength
        }
        input.frameLength=read
        let buffer:AVAudioPCMBuffer
        if source.sampleRate==Double(Sound.rate) { buffer=input }
        else {
            guard let format=AVAudioFormat(standardFormatWithSampleRate:Double(Sound.rate),channels:source.channelCount),
                  let converter=AVAudioConverter(from:source,to:format),
                  let out=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(ceil(seconds*Double(Sound.rate)))+32) else {
                throw MusicError.message("Couldn’t convert this clip to 48 kHz.")
            }
            guard let chunk=AVAudioPCMBuffer(pcmFormat:source,frameCapacity:8192),
                  let src=input.floatChannelData, let dst=chunk.floatChannelData else {
                throw CocoaError(.fileReadCorruptFile)
            }
            var consumed:AVAudioFrameCount=0, issue:NSError?
            let status=converter.convert(to:out,error:&issue) { requested,state in
                // Supplying more than requested can discard the converter's
                // final partial packet and shorten repeated sample loops.
                let count=min(requested,chunk.frameCapacity,input.frameLength-consumed)
                guard count>0 else {state.pointee = .endOfStream;return nil}
                chunk.frameLength=count
                for channel in 0..<Int(source.channelCount) {
                    dst[channel].update(from:src[channel]+Int(consumed),count:Int(count))
                }
                consumed+=count
                state.pointee = .haveData
                return chunk
            }
            if let issue { throw issue }
            if status == .error { throw CocoaError(.fileReadCorruptFile) }
            buffer=out
        }
        let n=min(Int(buffer.frameLength),Self.limit)
        guard let p=buffer.floatChannelData else { throw CocoaError(.fileReadCorruptFile) }
        var audio=[Float](repeating:0,count:2*n)
        for j in 0..<n {
            audio[j*2]=p[0][j]
            audio[j*2+1]=p[source.channelCount==1 ? 0:1][j]
        }
        try self.init(name:url.deletingPathExtension().lastPathComponent,samples:audio)
    }
}
extension Machine {
    func install(_ clip:AudioClip?,at i:Int) throws {
        if clips[i] === clip { return }
        let status:Int32
        if let clip { status=synthInstallSample(sound.core,Int32(i),clip.samples,UInt32(clip.frames)) }
        else { status=synthInstallSample(sound.core,Int32(i),nil,0) }
        guard status==1 else { throw MusicError.message("Not enough memory to load this sample.") }
        clips[i]=clip
    }
    func use(_ clip:AudioClip,on i:Int) throws {
        try install(clip,at:i)
        edit(i) { lane in
            lane.patch=Patch(sound:.sample,colour:0)
            lane.voice.tail=1
            lane.voice.contour=0
            lane.tone=1
        }
    }
}

extension Machine {
    func chop(_ i:Int,bars:Int) {
        let swing=groove.swing
        edit(i) { l in
            l.clear()
            l.patch.slices=16
            l.patch.fitBars=bars
            l.patch.tune=0
            l.patch.reverse=false
            l.patch.pinned=true
            l.voice.muted=false
            l.voice.rule=0
            l.voice.tail=1
            l.length=16*bars
            for n in 0..<16 {
                let step=n*bars
                l.set(step,true)
                let nudge=step%2==0 ? 0:-min(0.45,swing/2)
                l.cells[step]=Cell(note:n,velocity:1,nudge:nudge)
            }
        }
    }
    func shuffleSlices(_ i:Int) {
        if lanes[i].patch.slices==1 { chop(i,bars:1) }
        edit(i) { l in
            var order=Array(0..<l.patch.slices)
            let original=order
            order.shuffle()
            if order==original { order.reverse() }
            for n in 0..<l.length where l.has(n) {
                let old=l.cells[n].note ?? n
                l.cells[n].note=order[old%order.count]
            }
        }
    }
}
