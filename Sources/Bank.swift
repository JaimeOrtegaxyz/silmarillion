import Foundation

enum Family:Int,CaseIterable,Codable {
    case drum, bass, keys, field, object, fracture, classic, user
    var name:String { ["Drums","Bass","Keys","Fields","Objects","Fracture","Classic","Saved"][rawValue] }
}

// Only the sound travels with a patch. Levels, pans, routes, clocks, mutes,
// written notes and automation belong to the destination pad.
struct SoundPatch:Codable,Equatable {
    let name:String
    let family:Family
    let model:Timbre
    let tune:Int
    let tone:Double
    let colour:Double
    let tail:Double
    let design:Design?
    var kit:Kit?
    var valid:Bool {
        !name.isEmpty && name.count<=40 && (0...1).contains(tone) && (0...1).contains(colour)
        && (0...1).contains(tail) && (-24...24).contains(tune) && model != .sample
        && (model.native ? design?.valid==true:design==nil) && (kit?.valid ?? true)
    }
    func apply(to lane:inout Lane) {
        lane.patch.kit=kit
        lane.patch.label=name
        lane.patch.sound=model
        lane.patch.design=design
        lane.patch.tune=tune
        lane.patch.colour=colour
        lane.voice.tail=tail
        lane.tone=tone
    }
    static func capture(_ lane:Lane,row:Int,name:String)->SoundPatch {
        SoundPatch(name:name,family:.user,model:lane.instrument(row),tune:lane.patch.tune,
                   tone:lane.tone,colour:lane.patch.colour,tail:lane.voice.tail,design:lane.isNative ? lane.design:nil,kit:lane.patch.kit)
    }
}
enum Bank {
    static let factory:[SoundPatch]={
        var entries=[SoundPatch]()
        // Parameters in panel units. The first four values are the model's
        // brightness, decay, colour and texture. Time is in sixteenths.
        func sound(_ name:String,_ model:Timbre,_ tone:Int,_ tail:Int,_ colour:Int,_ texture:Int,
                   tune:Int=0, attack:Int=0, drift:Int=24, width:Int=35, room:Int=32, drive:Int=12,
                   play:Articulation = .hit, gate:Double=4, response:Int=48, harmony:Harmony = .single,
                   reel:Material = .strings, layer:Int=0, scan:Int=50, window:Int=54) {
            func f(_ i:Int)->Double {Double(i)/100}
            let family:Family
            switch model {
            case .piston,.wire,.foil,.relay:family = .drum
            case .mass,.rubber:family = .bass
            case .arc,.felt:family = .keys
            case .veil,.choir,.bowed,.tides:family = .field
            case .alloy,.vessel:family = .object
            default:family = .fracture
            }
            let d=Design(play:play,harmony:harmony,attack:f(attack),texture:f(texture),drift:f(drift),
                         width:f(width),space:f(room),drive:f(drive),gate:gate,response:f(response),
                         reel:reel,layer:f(layer),scan:f(scan),window:f(window))
            entries.append(SoundPatch(name:name,family:family,model:model,tune:tune,tone:f(tone),
                                      colour:f(colour),tail:f(tail),design:d))
        }
        // Q / W. Several roles for each source, from a short skin to a whole bed.
        sound("Anchor",.piston,48,43,35,38,drift:4,width:0,room:4,drive:24)
        sound("Undertow",.piston,19,68,19,16,tune:-2,drift:0,width:0,room:9,drive:17)
        sound("Ram",.piston,77,34,64,71,tune:1,width:10,room:3,drive:44,reel:.motor,layer:11,scan:24,window:13)
        sound("Felt kick",.piston,14,32,13,8,tune:3,drift:11,width:12,room:9,drive:8,reel:.cinders,layer:15,scan:71)
        sound("Spoke",.wire,44,39,39,55,tune:-3,drift:16,width:38,room:24,drive:18,reel:.debris,layer:21,scan:65,window:14)
        sound("Split rim",.wire,63,23,15,15,tune:8,drift:32,width:25,room:36,drive:33,reel:.metal,layer:27,scan:92,window:22)
        sound("Paper",.wire,76,29,78,93,tune:-6,drift:33,width:77,room:43,drive:8,reel:.cinders,layer:32,scan:18,window:20)
        sound("Tarmac",.wire,31,53,61,82,tune:-11,drift:48,width:68,room:36,drive:51,reel:.motor,layer:24,scan:48,window:44)
        sound("Needle",.foil,76,20,32,29,tune:4,drift:25,width:43,room:16,drive:6)
        sound("Sizzle",.foil,52,63,68,49,tune:-5,drift:27,width:81,room:35,drive:8,reel:.cinders,layer:27,scan:14,window:30)
        sound("Shiver",.foil,64,26,13,61,tune:-6,drift:56,width:85,room:52,play:.swarm,response:80,reel:.metal,layer:42,scan:37,window:7)
        sound("Oxide",.foil,23,52,41,77,tune:-12,drift:44,width:75,room:27,drive:35,reel:.debris,layer:44,scan:13,window:29)
        sound("Keybed",.relay,33,31,18,67,tune:-7,width:21,room:24,drive:18,reel:.cinders,layer:39,scan:37,window:47)
        sound("Tack",.relay,65,52,78,66,drift:9,width:55,room:36,drive:12,reel:.metal,layer:28,scan:52,window:33)
        sound("Gravel",.relay,19,67,11,58,tune:-17,drift:77,width:72,room:44,drive:31,play:.bounce,response:66,reel:.debris,layer:67,scan:18,window:10)
        sound("Fuse",.relay,92,23,39,77,tune:11,drift:47,width:74,room:17,drive:29,play:.swarm,response:93,reel:.cinders,layer:24,scan:73,window:16)
        // Low register. Preserve mono fundamentals under a moving upper layer.
        sound("Sounding",.mass,17,37,24,24,tune:-5,attack:6,drift:13,width:27,room:5,drive:18,play:.glide,gate:4,response:27)
        sound("Hull",.mass,32,34,69,55,tune:-12,attack:3,drift:47,width:59,room:14,drive:33,play:.glide,gate:3,response:34,reel:.motor,layer:25,scan:10,window:68)
        sound("Diesel",.mass,61,31,84,78,tune:-12,drift:69,width:57,room:14,drive:53,play:.hit,reel:.debris,layer:29,scan:38,window:9)
        sound("Floor",.mass,13,71,53,24,tune:-12,attack:42,drift:42,width:43,room:42,drive:12,play:.hold,gate:16,reel:.strings,layer:57,scan:22,window:91)
        sound("Melt",.rubber,19,32,17,18,tune:-7,attack:3,drift:8,width:12,room:6,drive:21,play:.glide,gate:3,response:32)
        sound("Tendon",.rubber,45,27,33,52,tune:-12,drift:34,width:31,room:8,drive:24,play:.glide,gate:2,response:23,reel:.motor,layer:14,scan:50,window:46)
        sound("Bore",.rubber,13,49,7,1,tune:-12,attack:11,drift:2,width:0,room:3,drive:4,play:.hold,gate:6)
        sound("Flex",.rubber,76,28,65,68,tune:-7,drift:55,width:12,room:17,drive:42,play:.hit,reel:.metal,layer:28,scan:27,window:24)
        // Tonal strokes and long voices.
        sound("Louvre",.arc,29,37,49,35,attack:13,drift:37,width:68,room:41,drive:19,play:.hold,gate:3,harmony:.ninth,reel:.vapour,layer:27,scan:52,window:85)
        sound("Cornet",.arc,61,48,21,56,tune:-12,attack:23,drift:52,width:53,room:57,drive:26,play:.glide,gate:6,response:35,reel:.strings,layer:49,scan:49,window:82)
        sound("Switch",.arc,52,17,77,81,tune:12,drift:17,width:39,room:33,drive:38,reel:.debris,layer:27,scan:23,window:15)
        sound("Hinge",.arc,17,44,69,44,tune:-12,attack:26,drift:88,width:68,room:71,drive:29,play:.hold,gate:6,harmony:.fifth,reel:.motor,layer:41,scan:80,window:53)
        sound("Wick",.felt,24,44,48,16,drift:17,width:53,room:66,drive:9,reel:.cinders,layer:13,scan:13,window:63)
        sound("Porcelain",.felt,58,48,76,61,tune:12,drift:23,width:61,room:73,drive:4,reel:.metal,layer:19,scan:57,window:40)
        sound("Worn keys",.felt,33,55,53,37,tune:-12,attack:9,drift:24,width:67,room:47,drive:24,play:.hold,gate:5,harmony:.open,reel:.strings,layer:33,scan:73,window:87)
        sound("Flare",.felt,14,64,23,12,attack:39,drift:58,width:82,room:84,drive:9,play:.hold,gate:8,harmony:.ninth,reel:.vapour,layer:57,scan:64,window:62)
        sound("Littoral",.veil,29,57,44,34,tune:-12,attack:46,drift:38,width:77,room:82,drive:9,play:.hold,gate:14,harmony:.open,reel:.strings,layer:52,scan:66,window:96)
        sound("Daybreak",.veil,45,64,63,23,attack:54,drift:44,width:88,room:92,drive:7,play:.hold,gate:13,harmony:.ninth,reel:.vapour,layer:38,scan:43,window:76)
        sound("Burnish",.veil,66,35,76,92,tune:-12,attack:25,drift:66,width:73,room:44,drive:33,play:.glide,gate:6,response:48,reel:.motor,layer:36,scan:62,window:21)
        sound("Distant",.veil,27,78,37,50,tune:12,attack:68,drift:54,width:86,room:98,drive:5,play:.hold,gate:24,reel:.strings,layer:95,scan:7,window:87)
        sound("Vespers",.choir,37,48,35,17,tune:-12,attack:47,drift:46,width:83,room:83,drive:6,play:.hold,gate:12,harmony:.open,reel:.vapour,layer:68,scan:32,window:92)
        sound("Chapel",.choir,52,76,61,9,attack:62,drift:38,width:73,room:94,drive:14,play:.hold,gate:16,harmony:.fifth,reel:.strings,layer:48,scan:84,window:78)
        sound("Whisper",.choir,31,59,21,87,attack:34,drift:72,width:83,room:76,drive:12,play:.glide,gate:8,response:73,reel:.cinders,layer:32,scan:77,window:70)
        sound("Mirage",.choir,68,40,87,42,tune:12,attack:23,drift:69,width:86,room:66,drive:22,play:.hold,gate:4,harmony:.close,reel:.metal,layer:29,scan:24,window:32)
        sound("Keel",.bowed,23,61,52,34,tune:-12,attack:34,drift:37,width:61,room:72,drive:17,play:.glide,gate:12,response:46,reel:.strings,layer:72,scan:67,window:87)
        sound("Frost",.bowed,62,51,71,48,attack:36,drift:52,width:82,room:82,drive:9,play:.hold,gate:14,harmony:.fifth,reel:.metal,layer:32,scan:24,window:67)
        sound("Swell",.bowed,37,69,28,38,attack:57,drift:44,width:89,room:91,drive:13,play:.hold,gate:16,harmony:.open,reel:.strings,layer:88,scan:22,window:96)
        sound("Bristle",.bowed,43,27,64,92,attack:14,drift:78,width:68,room:46,drive:27,play:.swarm,response:31,reel:.debris,layer:54,scan:12,window:25)
        sound("Shore",.tides,42,54,12,46,tune:-7,attack:40,drift:66,width:94,room:74,drive:5,play:.hold,gate:16,reel:.cinders,layer:37,scan:36,window:84)
        sound("Gantry",.tides,28,66,68,11,tune:-12,attack:25,drift:55,width:79,room:63,drive:24,play:.hold,gate:10,reel:.motor,layer:72,scan:14,window:56)
        sound("Vapour",.tides,68,65,48,25,attack:69,drift:48,width:85,room:92,drive:8,play:.hold,gate:22,reel:.vapour,layer:79,scan:47,window:92)
        sound("Spume",.tides,81,26,17,98,tune:5,attack:12,drift:87,width:76,room:69,drive:14,play:.swarm,response:48,reel:.cinders,layer:74,scan:52,window:22)
        // Bodies. The scale and the surface can be moved independently.
        sound("Brass",.alloy,39,66,36,73,tune:-9,drift:28,width:61,room:62,drive:19,reel:.metal,layer:43,scan:32,window:47)
        sound("Rivet",.alloy,61,39,89,52,drift:42,width:71,room:56,drive:17,play:.bounce,response:71,reel:.cinders,layer:29,scan:18,window:26)
        sound("Rails",.alloy,23,74,77,92,tune:-16,attack:21,drift:68,width:76,room:82,drive:32,play:.hold,gate:8,reel:.motor,layer:51,scan:81,window:86)
        sound("Glass",.alloy,68,61,24,76,tune:12,drift:29,width:73,room:87,drive:6,reel:.vapour,layer:27,scan:28,window:83)
        sound("Bamboo",.vessel,32,51,54,42,tune:-7,drift:28,width:53,room:37,drive:13,reel:.debris,layer:26,scan:32,window:33)
        sound("Skitter",.vessel,59,37,73,47,tune:5,drift:44,width:82,room:55,drive:7,play:.bounce,response:62,reel:.metal,layer:47,scan:74,window:32)
        sound("Cistern",.vessel,19,81,27,88,tune:-17,drift:53,width:75,room:89,drive:21,reel:.cinders,layer:32,scan:46,window:69)
        sound("Splinters",.vessel,49,36,83,37,tune:7,drift:93,width:77,room:42,drive:27,play:.swarm,response:61,reel:.debris,layer:61,scan:25,window:15)
        // Fracture. Two sources for pitched feedback and irregular micro-events.
        sound("Buckle",.fault,41,36,27,69,tune:-12,drift:54,width:63,room:23,drive:45,reel:.motor,layer:28,scan:87,window:32)
        sound("Serrate",.fault,74,19,82,98,drift:78,width:73,room:17,drive:59,play:.swarm,response:81,reel:.debris,layer:37,scan:36,window:8)
        sound("Weld",.fault,26,56,63,92,tune:-19,attack:12,drift:78,width:49,room:36,drive:38,play:.glide,gate:7,response:32,reel:.metal,layer:34,scan:38,window:44)
        sound("Latchkey",.fault,67,41,46,47,tune:5,attack:5,drift:37,width:53,room:47,drive:17,play:.bounce,response:42,reel:.cinders,layer:48,scan:28,window:27)
        sound("Shear",.shards,47,27,77,56,tune:-5,drift:71,width:83,room:22,drive:23,reel:.debris,layer:49,scan:37,window:18)
        sound("Scrap",.shards,61,46,23,74,tune:-12,drift:62,width:76,room:36,drive:32,play:.swarm,response:73,reel:.metal,layer:51,scan:75,window:15)
        sound("Rattle",.shards,85,19,91,31,tune:8,drift:72,width:87,room:27,drive:17,play:.bounce,response:48,reel:.cinders,layer:64,scan:18,window:49)
        sound("Silt",.shards,31,73,48,93,tune:-7,attack:19,drift:95,width:86,room:56,drive:47,play:.hold,gate:5,reel:.debris,layer:86,scan:54,window:64)
        for model in Timbre.allCases where !model.native && model != .sample {
            entries.append(SoundPatch(name:model.name,family:.classic,model:model,tune:0,tone:0.5,
                                      colour:0.5,tail:0.5,design:nil))
        }
        return entries
    }()
    static func find(_ name:String)->SoundPatch { factory.first { $0.name==name }! }
    static var userFile:URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
            .appendingPathComponent("Silmarillion/Sounds.json")
    }
    static func read(_ url:URL=userFile)throws->[SoundPatch] {
        guard FileManager.default.fileExists(atPath:url.path) else {return []}
        let records=try JSONDecoder().decode([SoundPatch].self,from:Data(contentsOf:url))
        guard records.allSatisfy({ $0.valid && $0.family == .user }) else {throw CocoaError(.fileReadCorruptFile)}
        return records
    }
    static func write(_ saved:[SoundPatch],_ url:URL=userFile)throws {
        guard saved.allSatisfy({ $0.valid && $0.family == .user }) else {throw CocoaError(.fileWriteUnknown)}
        try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(saved).write(to:url,options:.atomic)
    }
}


struct KitTrim:Codable,Equatable {
    var tune=0
    var level=100
    var pan=0
    var valid:Bool { (-24...24).contains(tune) && (0...150).contains(level) && (-100...100).contains(pan) }
}
struct Kit:Codable,Equatable {
    var name:String
    var slots:[SoundPatch]
    var trims:[Int:KitTrim]?
    subscript(slot:Int)->KitTrim {
        get {trims?[slot] ?? KitTrim()}
        set {
            var edits=trims ?? [:]
            edits[slot]=newValue == KitTrim() ? nil:newValue
            trims=edits.isEmpty ? nil:edits
        }
    }
    var valid:Bool { (trims?.allSatisfy({(0..<8).contains($0.key) && $0.value.valid}) ?? true)
        && slots.count==8 && !name.isEmpty && name.count<=40 && slots.allSatisfy { $0.kit==nil && $0.valid && $0.model.native } }
    static let factory:[Kit]=[
        Kit(name:"Break",slots:["Anchor","Spoke","Needle","Sizzle","Split rim","Keybed","Oxide","Fuse"].map(Bank.find)),
        Kit(name:"Depot",slots:["Ram","Tarmac","Tack","Gravel","Paper","Shear","Rattle","Serrate"].map(Bank.find)),
        Kit(name:"Ceramic",slots:["Felt kick","Bamboo","Rivet","Cistern","Tack","Skitter","Glass","Splinters"].map(Bank.find)),
        Kit(name:"Dust",slots:["Felt kick","Paper","Keybed","Shiver","Wick","Oxide","Spume","Rattle"].map(Bank.find)),
        Kit(name:"Circuit",slots:["Buckle","Switch","Serrate","Scrap","Fuse","Flex","Latchkey","Shear"].map(Bank.find)),
        Kit(name:"Weight",slots:["Undertow","Ram","Brass","Rails","Gantry","Tarmac","Cistern","Weld"].map(Bank.find))
    ]
    func apply(to lane:inout Lane) {
        lane.patch.sound=slots[0].model
        lane.patch.label=name;lane.patch.kit=self
        lane.patch.tune=0
        lane.patch.colour=0.5;lane.tone=0.5;lane.voice.tail=0.5
        lane.patch.design=Design(width:0.64,space:0.18,drive:0.19)
    }
}
extension Lane {
    func kitSounds(_ index:Int)->[RowSpec]? {
        guard let kit=patch.kit else {return nil}
        // A kit slot is a snapshot, not a lookup into a mutable sound library.
        // Transpose, brightness, colour and tail trim the whole kit together.
        return kit.slots.enumerated().map { i,patch in
            var slot=self
            patch.apply(to:&slot)
            slot.tone=max(0,min(1,slot.tone+tone-0.5))
            slot.patch.colour=max(0,min(1,slot.patch.colour+self.patch.colour-0.5))
            slot.voice.tail=max(0,min(1,slot.voice.tail+voice.tail-0.5))
            if slot.design.play.gated { slot.design.play = .hit }
            var spec=slot.spec(index)
            spec.kit=1
            let trim=kit[i]
            spec.tune=Int32(max(-24,min(24,slot.patch.tune+self.patch.tune+trim.tune)))
            spec.gain=Float(trim.level)/100
            spec.pan=Float(trim.pan)/100
            spec.voicing=0
            return spec
        }
    }
}


enum Selection:Equatable {
    case patch(SoundPatch), kit(Kit), slot(Int,SoundPatch), sample, phrase(Phrase)
    var name:String {
        switch self {
        case .patch(let p),.slot(_,let p):return p.name
        case .kit(let k):return k.name
        case .sample:return "Sample"
        case .phrase(let p):return p.name
        }
    }
    var model:String {
        switch self {
        case .patch(let p),.slot(_,let p):return p.model.name
        case .kit:return "8 sounds"
        case .sample:return "Audio"
        case .phrase(let p):return "\(p.length) steps"
        }
    }
    func apply(to lane:inout Lane) {
        switch self {
        case .kit(let k):k.apply(to:&lane)
        case .phrase(let p):p.apply(to:&lane)
        case .patch(let patch):patch.apply(to:&lane)
        case .slot(let i,let patch):
            if lane.patch.kit != nil {
                lane.patch.kit?.slots[i]=patch
                if i==0 {lane.patch.sound=patch.model}
            }
        case .sample:
            lane.patch.sound = .sample;lane.patch.label=nil;lane.patch.design=nil;lane.patch.kit=nil
            lane.tone=1;lane.voice.tail=1;lane.patch.colour=0
        }
    }
}

