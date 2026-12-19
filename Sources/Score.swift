import Foundation

struct Voice: Codable, Equatable {
    var gain = 0.8, tail = 0.5
    var muted = false
    var rule = 0, source = 0, delay = 0, contour = 0
    var valid: Bool {
        (0...1).contains(gain) && (0...1).contains(tail) && (0...3).contains(rule) &&
        (0...3).contains(source) && (0...15).contains(delay) && (0...3).contains(contour)
    }
}

struct Patch: Codable, Equatable {
    var sound: Timbre?
    var design:Design?
    var label:String?
    var kit:Kit?
    var tune=0
    var pan=0.0, colour=0.5
    var start=0.0, end=1.0
    var slices=1
    var fitBars:Int?
    var reverse=false, pinned=false
    var valid: Bool {
        (design?.valid ?? true) && (kit == nil || (kit?.valid == true && (sound?.native ?? false))) && (label?.count ?? 0)<=80 && (-24...24).contains(tune) && (-1...1).contains(pan) && (0...1).contains(colour)
        && start>=0 && end<=1 && end-start>=0.001 && [1,2,4,8,16].contains(slices) && [0,1,2,4].contains(fitBars ?? 0)
    }
}

enum Axis: Int, Codable, CaseIterable {
    case tone, density, decay, rotation, level, note, colour, pan
    var name: String { ["Tone","Hits","Decay","Shift","Level","Notes","Colour","Pan"][rawValue] }
}

struct Cell: Codable, Equatable {
    // Note is a scale degree. Nil inherits a live chord / contour.
    var note: Int?
    var velocity=0.0
    var tone: Double?
    var decay: Double?
    var nudge=0.0
    var chance=1.0
    var rolls=1
    var condition=0
    var gate:Double?
    var stack:UInt16?
    var valid: Bool {
        (0...15).contains(note ?? 0) && (0...1.2).contains(velocity) &&
        (0...1).contains(tone ?? 0) && (0...1).contains(decay ?? 0) &&
        (-0.45...0.45).contains(nudge) && (0...1).contains(chance)
        && (0.125...64).contains(gate ?? 1) && (stack?.nonzeroBitCount ?? 0)<=3
        && (1...8).contains(rolls) && (0...3).contains(condition)
    }
    var spec: GridCell {
        GridCell(note:Int16(note ?? -1),rolls:Int16(rolls),condition:Int16(condition),
                 velocity:Float(velocity),tone:Float(tone ?? -1),decay:Float(decay ?? -1),
                 chance:Float(chance),nudge:Float(nudge),notes:stack ?? 0,gate:Float(gate ?? 0),shade:0,shape:0,level:0,place:0)
    }
    var locked: Bool {
        note != nil || gate != nil || stack != nil || tone != nil || decay != nil || rolls>1 || nudge != 0 || chance<1 || condition != 0
    }
}
struct Lane: Codable, Equatable {
    var voice=Voice()
    var patch=Patch()
    var motion:[Int:[Int:Double]]?
    var connection:Connection?
    var shift=0
    var cells=Array(repeating:Cell(),count:64)
    var bits: Int
    var length: Int
    var tone: Double
    init(bits:Int,length:Int,tone:Double) {
        self.bits=bits
        self.length=length
        self.tone=tone
    }
    var valid: Bool {
        (1...64).contains(length) && (0..<64).contains(shift) && (0...1).contains(tone)
        && motionValid && (connection?.valid ?? true) && voice.valid && patch.valid && cells.count==64 && cells.allSatisfy { $0.valid }
    }
    // Support the 16-entry accents array in existing files. Persist sparse
    // note data, including temporarily hidden steps beyond a shortened loop.
    enum CodingKeys: String,CodingKey { case sound,patch,shift,accents,locks,bits,length,tone,motion,connection }
    init(from decoder: Decoder) throws {
        let c=try decoder.container(keyedBy:CodingKeys.self)
        voice=try c.decodeIfPresent(Voice.self,forKey:.sound) ?? Voice()
        patch=try c.decodeIfPresent(Patch.self,forKey:.patch) ?? Patch()
        motion=try c.decodeIfPresent([Int:[Int:Double]].self,forKey:.motion)
        connection=try c.decodeIfPresent(Connection.self,forKey:.connection)
        shift=try c.decodeIfPresent(Int.self,forKey:.shift) ?? 0
        bits=try c.decode(Int.self,forKey:.bits)
        length=try c.decode(Int.self,forKey:.length)
        tone=try c.decode(Double.self,forKey:.tone)
        if let a=try c.decodeIfPresent([Double].self,forKey:.accents) {
            guard a.count==16 else { throw CocoaError(.fileReadCorruptFile) }
            for i in a.indices { cells[i].velocity=a[i] }
        }
        if let locks=try c.decodeIfPresent([Int:Cell].self,forKey:.locks) {
            for (i,cell) in locks {
                guard cells.indices.contains(i) else { throw CocoaError(.fileReadCorruptFile) }
                cells[i]=cell
            }
        }
        guard valid else { throw CocoaError(.fileReadCorruptFile) }
    }
    func encode(to encoder:Encoder) throws {
        var c=encoder.container(keyedBy:CodingKeys.self)
        try c.encode(voice,forKey:.sound)
        try c.encode(patch,forKey:.patch)
        try c.encodeIfPresent(motion,forKey:.motion)
        try c.encodeIfPresent(connection,forKey:.connection)
        try c.encode(shift,forKey:.shift)
        try c.encode(bits,forKey:.bits)
        try c.encode(length,forKey:.length)
        try c.encode(tone,forKey:.tone)
        var locks=[Int:Cell]()
        for i in cells.indices where cells[i] != Cell() { locks[i]=cells[i] }
        try c.encode(locks,forKey:.locks)
    }
    func instrument(_ i:Int) -> Timbre { patch.sound ?? Timbre.allCases[i] }
    func spec(_ i:Int) -> RowSpec {
        let d=design, link=route
        return RowSpec(bits:UInt64(bitPattern:Int64(bits)),steps:Int32(length),instrument:Int32(instrument(i).rawValue),
                rule:Int32(voice.rule),source:Int32(voice.source),delay:Int32(voice.delay),
                muted:voice.muted ? 1:0,contour:Int32(voice.contour),tune:Int32(patch.tune),
                slices:Int32(patch.slices),fitBars:Int32(patch.fitBars ?? 0),reverse:patch.reverse ? 1:0,protect:patch.pinned ? 1:0,
                gain:Float(voice.gain*1.25),tone:Float(tone),decay:Float(voice.tail),
                pan:Float(patch.pan),colour:Float(patch.colour),start:Float(patch.start),end:Float(patch.end),
                articulation:Int32(isNative ? d.play.rawValue:0),voicing:Int32(d.harmony.rawValue),
                coupling:Int32(isNative ? link.mode.rawValue:0),input:Int32(link.input),reel:Int32(d.reel.rawValue),kit:0,
                attack:Float(d.attack),grain:Float(d.texture),drift:Float(d.drift),spread:Float(d.width),
                depth:Float(d.space),drive:Float(d.drive),gate:Float(d.gate),response:Float(d.response),amount:Float(link.amount),
                layer:Float(d.layer),scan:Float(d.scan),window:Float(d.window))
    }
    var count: Int { (bits & (length==64 ? -1:(1<<length) &- 1)).nonzeroBitCount }
    func has(_ i:Int) -> Bool { bits & (1<<i) != 0 }
    func index(_ step:Int,_ origin:Int) -> Int {
        let n=step-(length>16 ? origin:0)
        return (n%length+length)%length
    }
    mutating func set(_ n:Int,_ on:Bool) {
        if on { bits |= 1<<n }
        else { bits &= ~(1<<n); cells[n]=Cell() }
    }
    mutating func rotate(_ delta:Int) {
        let old=self
        for n in 0..<length {
            let j=((n+delta)%length+length)%length
            set(j,old.has(n))
            cells[j]=old.cells[n]
        }
        shift=((shift+delta)%length+length)%length
        if let motion=old.motion {
            for (axis,points) in motion {
                var copy=points
                for i in 0..<length { copy[(i+delta%length+length)%length]=points[i] }
                self.motion?[axis]=copy
            }
        }
    }
    mutating func distribute(_ hits:Int,origin:Int) {
        // Carry expressive values in onset order instead of erasing a melody
        // when one finger asks for another pulse.
        let old=(0..<length).filter { has($0) }.map { cells[$0] }
        let newBits=Self.rhythm(length:length,pulses:hits,offset:origin)
        shift=origin%length
        var j=0
        for i in 0..<length {
            set(i,newBits & (1<<i) != 0)
            if has(i) {
                cells[i]=old.isEmpty ? Cell():old[j%old.count]
                j+=1
            }
        }
    }
    mutating func clear() {
        bits=0; shift=0; motion=nil
        cells=Array(repeating:Cell(),count:64)
    }
    static func rhythm(length:Int,pulses:Int,offset:Int) -> Int {
        var result=0
        for n in 0..<length where (n*pulses)%length<pulses {
            result |= 1<<((n+offset)%length)
        }
        return result
    }
    mutating func repeatTo(_ newLength:Int) {
        let old=self
        length=max(1,min(64,newLength))
        if length>old.length {
            for n in old.length..<length {
                set(n,old.has(n%old.length))
                cells[n]=old.cells[n%old.length]
                if let motion=old.motion {
                    for (axis,points) in motion { self.motion?[axis]?[n]=points[n%old.length] }
                }
            }
        }
        shift%=length
    }
}

struct Groove: Codable, Equatable {
    var swing=0.0, echo=0.0, feedback=0.43
    var seed=239, cycle=4, transpose=0
    var order=[0,1,2,3]
    var degrees:[Int]?
    var bars=[0,0,0,0]  // 0 follows the longest lane
    var mappings:[Int:[Axis]]?
    var padModes=[Int:Int]() // row to play mode override
    var playMode=0
    var quantize=1.0
    var valid: Bool {
        (0...1).contains(swing) && (0...1).contains(echo) && (0...0.85).contains(feedback)
        && (0...9999).contains(seed) && (0...16).contains(cycle) && (-6...5).contains(transpose)
        && (1...16).contains(order.count) && order.allSatisfy { (0...3).contains($0) }
        && bars.count==4 && bars.allSatisfy { (0...16).contains($0) }
        && (degrees?.count ?? 4)==4 && (degrees?.allSatisfy { (-7...7).contains($0) } ?? true)
        && (mappings?.allSatisfy { (0...3).contains($0.key) && $0.value.count==2 && Set($0.value).count==2 } ?? true)
        && padModes.allSatisfy { (0...3).contains($0.key) && (0...2).contains($0.value) }
        && (0...3).contains(playMode) && (0...1).contains(quantize)
    }
}
