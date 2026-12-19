import AVFoundation

enum Timbre: Int, Codable, CaseIterable {
    case kick, snare, metal, fm, bass, pluck, cloud, dust, sample
    case piston, wire, foil, relay, mass, rubber, arc, felt
    case veil, choir, bowed, tides, alloy, vessel, fault, shards
    var name: String {
        ["Kick","Snare","Metal","FM","Bass","Pluck","Cloud","Dust","Sample",
         "Piston","Wire","Foil","Relay","Mass","Rubber","Arc","Felt",
         "Veil","Choir","Bowed","Tides","Alloy","Vessel","Fault","Shards"][rawValue]
    }
    var colourName: String {
        ["Punch","Noise","Air","Index","Glide","Material","Bloom","Flutter","Attack",
         "Pitch drop","Wires","Ring","Latch","Detune","Bend","Pulse","Tine",
         "Chorus","Vowel","Edge","Whistle","Stretch","Shape","Ratio","Speed"][rawValue]
    }
    var textureName: String {
        ["Shell","Flam","Metal","Body","Growl","Fold","Resonance","Hammer",
         "Saw","Breath","Friction","Spray","Ring","Ring","Feedback","Fray"][max(0,rawValue-9)]
    }
    var native:Bool { rawValue>=9 }
    var low:Bool { self == .bass || self == .mass || self == .rubber }
    var melodic:Bool { [.bass,.pluck,.cloud].contains(self) || rawValue>=13 }
    var drum:Int? {
        switch self {
        case .kick,.piston:return 36
        case .snare,.wire:return 38
        case .metal,.foil:return 42
        case .relay:return 37
        default:return nil
        }
    }
}

enum AudioCommand: Int32 {
    case key=0, release=2, panic=3, tap=4, transport=6, chord=7, repeatSlice=8
    case launch=11, chain=12, scale=13, live=14, groove=15, mix=16, solo=17, audition=18, touch=19, bend=20, lift=21, cell=22, hush=23, damp=24
}

enum MusicError: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}

final class Sound {
    static let rate = 48000
    let core: OpaquePointer
    private var engine: AVAudioEngine?
    private var trim: Float = 1

    // Owned for the lifetime of the process, including offline bounces.
    static let reels:NSData? = {
        let url=Bundle.main.url(forResource:"Reels",withExtension:"pcm") ??
            URL(fileURLWithPath:"Materials/Reels.pcm")
        guard let data=try? NSData(contentsOf:url,options:[]),
              data.length==Int(ReelCount*ReelFrames)*2 else {return nil}
        return data
    }()
    init() {
        core=synthCreate(Double(Self.rate))!
        if let reels=Self.reels {
            synthSetReels(core,reels.bytes.assumingMemoryBound(to:Int16.self))
        }
    }

    func enableMemory(seconds: Int) throws {
        guard synthEnableMemory(core,Int32(seconds)) != 0 else {
            throw MusicError.message("There isn’t enough memory for the audio history.")
        }
    }
    func start(muted:Bool=false) throws {
        try enableMemory(seconds:110)
        let engine = AVAudioEngine()
        self.engine = engine
        let format = AVAudioFormat(standardFormatWithSampleRate:Double(Self.rate),channels:2)!
        let synth = core
        let source = AVAudioSourceNode(format:format) { _,_,n,data in
            let buffers=UnsafeMutableAudioBufferListPointer(data)
            synthRender(synth,buffers[0].mData!.assumingMemoryBound(to:Float.self),
                        buffers[1].mData!.assumingMemoryBound(to:Float.self),Int32(n))
            return noErr
        }
        engine.attach(source)
        engine.connect(source,to:engine.mainMixerNode,format:format)
        if muted { engine.mainMixerNode.outputVolume=0 }
        engine.prepare()
        try engine.start()
    }
    func send(_ action: AudioCommand,_ id: Int,_ value: Double = 0,_ y: Double = 0,
              _ force: Double = 0,_ pan: Double = 0) {
        synthSend(core,Command(id:Int32(id),action:action.rawValue,midi:Float(value),
                              height:Float(y),force:Float(force),pan:Float(pan)))
    }
    func sendLane(_ lane: Lane,_ index: Int, preview: Bool = false) {
        let row=lane.spec(index%4)
        func publish(_ cells:UnsafePointer<GridCell>?) {
            if let slots=lane.kitSounds(index%4) { synthSetKit(core,Int32(index),row,cells,slots) }
            else {synthSetRow(core,Int32(index),row,cells)}
        }
        if preview { publish(nil); return }
        lane.cells.withUnsafeBufferPointer { cells in
            withUnsafeTemporaryAllocation(of:GridCell.self,capacity:64) { buffer in
                for i in 0..<64 { buffer[i]=cells[i].spec }
                lane.writeMotion(into:buffer)
                publish(buffer.baseAddress!)
            }
        }
    }
    func setMix(room: Double, volume: Double) {
        synthControls(core,Float(room),Float(volume)*trim)
    }
    func stop() { engine?.stop() }
    func resumeIfNeeded() throws {
        if let engine, !engine.isRunning { try engine.start() }
    }
    deinit { stop(); synthFree(core) }
}
