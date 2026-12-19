import Foundation

enum PhraseFamily:Int,Codable,CaseIterable {
    case kit, pulse, bass, melody, chords, fields, saved
    var name:String { ["Kits","Pulses","Bass","Melodies","Chords","Fields","Saved"][rawValue] }
}

// A phrase is written material, independent of its original sound and mix.
// Captures keep expressive step locks. Modulation, routing and samples stay
// with the receiving pad. All pitch arithmetic is in scale degrees.
struct Phrase:Codable,Equatable {
    let name:String
    let family:PhraseFamily
    let length:Int
    let events:[Int:Cell]
    init(_ title:String,_ lane:Lane,_ role:PhraseFamily = .saved) {
        name=title;family=role;length=lane.length
        events=Dictionary(uniqueKeysWithValues:(0..<lane.length).compactMap {
            lane.has($0) ? ($0,lane.cells[$0]):nil
        })
    }
    var valid:Bool {
        !name.isEmpty && name.count<=40 && (1...64).contains(length) && !events.isEmpty
        && events.allSatisfy { (0..<length).contains($0.key) && $0.value.valid }
    }
    func apply(to lane:inout Lane) {
        lane.bits=0;lane.length=length;lane.shift=0
        lane.cells=Array(repeating:Cell(),count:64)
        for (n,var cell) in events {
            if lane.patch.kit != nil {
                var degrees=[Int]()
                for key in cell.degrees where !degrees.contains(key%8) {degrees.append(key%8)}
                cell.setNotes(degrees)
                cell.gate=nil
            }
            lane.set(n,true);lane.cells[n]=cell
        }
    }
    // A stable rank per event lets a player thin, fill and retreat without
    // rerolling the phrase. The first onset and downbeats are changed last.
    func variation(density:Double,turn:Double,seed:Int)->Phrase {
        guard density != 0 || turn != 0 else {return self}
        var l=Lane(bits:0,length:length,tone:0.5)
        apply(to:&l)
        let keys=events.keys.sorted()
        guard let head=keys.first else {return self}
        func rank(_ i:Int,_ salt:Int)->Double {
            var x=UInt32(truncatingIfNeeded:i*107+seed*1231+salt*397)
            x=(x^(x>>16)) &* 0x7feb352d
            x=(x^(x>>15)) &* 0x846ca68b
            return Double((x^(x>>16))&65535)/65536
        }
        let drum=family == .kit || family == .pulse
        for i in 0..<length where i != head {
            let downbeat=i%4==0
            if var c=events[i] {
                let strength=c.velocity==0 ? 0.75:c.velocity
                if density<0 {
                    let importance=0.45*rank(i,1)+0.32*strength+(downbeat ? 0.22:0)
                    if importance < -density {l.set(i,false);continue}
                }
                if turn>rank(i,2)+(downbeat ? 0.47:0) {
                    let sign=rank(i,3)<0.5 ? 1:-1
                    if family == .kit {
                        let n=c.note ?? 0
                        c.setNotes([n<=1 ? n:[2,3,4,5,6,7][Int(rank(i,5)*6)]])
                    } else if !c.degrees.isEmpty {
                        let amount=sign*(turn>0.65 ? 2:1)
                        let delta=max(-(c.degrees.min() ?? 0),min(15-(c.degrees.max() ?? 0),amount))
                        c.setNotes(c.degrees.map { $0+delta })
                    }
                    if drum && !downbeat && rank(i,6)<0.36 {c.rolls=rank(i,7)<0.5 ? 2:3}
                    c.nudge=max(-0.45,min(0.45,c.nudge+0.16*Double(sign)*turn))
                    c.velocity=min(1.1,strength*(0.71+0.57*rank(i,8)))
                    l.cells[i]=c
                }
                continue
            }
            if density>0 && rank(i,9)<density*(drum ? 0.93:0.52) {
                let next=keys.first(where:{ $0>i }) ?? head
                var c=events[next]!
                c.velocity=max(0.24,(c.velocity==0 ? 0.73:c.velocity)*(0.38+0.39*rank(i,10)))
                c.rolls=1;c.condition=0;c.chance=1
                c.nudge=(rank(i,11)-0.5)*0.12
                if family == .kit { c.setNotes([rank(i,12)<0.54 ? 2:5]) }
                if let gate=c.gate { c.gate=min(gate,max(0.5,Double((next-i+length)%length)-0.25)) }
                l.set(i,true);l.cells[i]=c
            }
        }
        return Phrase(name,l,family)
    }
    static var savedURL:URL {Bank.userFile.deletingLastPathComponent().appendingPathComponent("Phrases.json")}
    static func read(_ url:URL=savedURL)throws->[Phrase] {
        guard FileManager.default.fileExists(atPath:url.path) else {return []}
        let array=try JSONDecoder().decode([Phrase].self,from:Data(contentsOf:url))
        guard array.allSatisfy({ $0.valid && $0.family == .saved }) else {throw CocoaError(.fileReadCorruptFile)}
        return array
    }
    static func write(_ saved:[Phrase],_ url:URL=savedURL)throws {
        guard saved.allSatisfy({$0.valid && $0.family == .saved}) else {throw CocoaError(.fileWriteUnknown)}
        try FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
        try JSONEncoder().encode(saved).write(to:url,options:.atomic)
    }
    static let library:[Phrase]={
        var result=[Phrase]()
        // Some studies are built from these phrases. Others are purposely
        // short, open forms that wait for a second voice.
        func extract(_ name:String,_ group:PhraseFamily,_ piece:Int,_ part:Int,_ row:Int) {
            let lane=Pieces.all[piece].variations![part][row]
            result.append(Phrase(name,lane,group))
        }
        func pattern(_ name:String,_ group:PhraseFamily,_ length:Int,_ on:[Int],_ notes:[Int],
                     _ velocities:[Int],_ gates:[Double]=[],_ edit:((inout Lane)->Void)?=nil) {
            var l=Lane(bits:0,length:length,tone:0.5)
            l.notes(on,notes,velocities,gates)
            edit?(&l)
            result.append(Phrase(name,l,group))
        }
        extract("Inlet",.kit,0,0,0)
        extract("Half step",.kit,2,0,0)
        extract("Machine",.kit,4,0,0)
        extract("Stepping",.kit,0,2,0)
        pattern("Offset",.kit,16,[0,2,4,5,7,10,12,14,15],[0,2,1,2,0,0,1,3,5],[101,53,92,34,74,96,106,52,47]) {
            $0.cells[4].nudge=0.13;$0.cells[15].rolls=3;$0.cells[10].setNotes([0,2])
        }
        pattern("Hollow",.kit,15,[0,3,5,6,8,10,11,14],[0,4,1,2,0,5,2,1],[95,71,87,49,81,57,69,78]) {
            $0.cells[6].rolls=2;$0.cells[11].chance=0.72
        }
        pattern("Bedrock",.pulse,16,[0,4,8,12],[0,0,0,0],[100,82,89,78])
        pattern("Hocket",.pulse,16,[2,3,6,9,10,14,15],[0,0,1,0,0,2,1],[71,36,84,48,72,82,38]) {
            $0.cells[15].rolls=2;$0.cells[3].nudge = -0.15
        }
        pattern("Five in 13",.pulse,13,[0,3,6,8,11],[0,2,0,1,2],[98,73,84,49,65])
        pattern("Ratchet",.pulse,16,[0,6,9,11,13],[0,0,4,1,2],[83,62,91,44,87]) {
            $0.cells[6].rolls=2;$0.cells[9].rolls=3;$0.cells[13].rolls=5
        }
        pattern("Backbeat",.pulse,16,[3,4,10,12,15],[0,0,0,0,1],[28,94,36,100,38]) {
            $0.cells[3].chance=0.65;$0.cells[12].nudge=0.1;$0.cells[15].condition=2
        }
        pattern("Orbit",.pulse,23,[1,4,9,15,19],[2,0,0,4,1],[66,86,71,93,81])
        extract("Inlet",.bass,0,0,1)
        extract("Two bars",.bass,2,0,1)
        extract("Pressure",.bass,4,2,1)
        pattern("Underside",.bass,16,[0,3,5,7,11,14],[0,7,6,0,2,4],[94,62,71,84,65,72],[2,2.5,2.5,3,2.5,1.75])
        pattern("Suspended",.bass,32,[0,9,14,23],[0,5,3,4],[88,72,79,74],[10,4,10,8])
        pattern("Broken",.bass,15,[0,2,6,8,9,12],[0,4,2,0,7,5],[96,59,72,64,43,84],[1.25,1,2,1.25,2,3.5])
        extract("Afterimage",.melody,2,0,3)
        extract("Reply",.melody,0,1,2)
        pattern("Skipping",.melody,12,[0,2,3,6,7,10],[4,8,7,9,6,2],[89,62,78,66,84,58],[2,1,2.5,0.75,2,1.5])
        pattern("Contour",.melody,16,[1,5,7,8,10,14],[7,9,11,7,6,4],[84,63,52,83,59,73],[3,1,1.25,1,2,2])
        pattern("Overhang",.melody,19,[0,6,11,15,18],[9,6,7,11,6],[81,71,87,63,54],[7,4,4.5,2,1.25])
        pattern("Thread",.melody,7,[0,2,4,5],[0,4,7,2],[87,48,79,56],[1.5,1,0.75,2])
        extract("Openings",.chords,0,0,2)
        extract("Suspensions",.chords,2,0,2)
        extract("Resolution",.chords,2,1,2)
        extract("Descending",.chords,1,2,2)
        pattern("Sevenths",.chords,32,[0,7,16,24],[0,4,5,3],[84,73,76,81],[6.5,8.5,6,7]) {
            $0.cells[0].setNotes([0,2,4,6]);$0.cells[7].setNotes([4,6,8,11])
            $0.cells[16].setNotes([5,7,9,11]);$0.cells[24].setNotes([3,5,7,9])
        }
        pattern("Stabs",.chords,16,[2,7,10,14],[0,2,0,3],[79,83,68,72],[1.25,0.75,1.75,1]) {
            for n in [2,7,10,14] {let root=$0.cells[n].note!;$0.cells[n].setNotes([root,root+4,root+9])}
        }
        extract("Blue hour",.fields,1,0,1)
        extract("Vespers",.fields,1,1,2)
        extract("Low arc",.fields,1,0,0)
        extract("High arc",.fields,1,0,2)
        pattern("Pedal",.fields,64,[0],[0],[83],[63.5])
        pattern("Overtones",.fields,47,[0,13,29],[0,4,6],[67,57,73],[21,22,17.5]) {
            $0.cells[0].setNotes([0,7]);$0.cells[13].setNotes([4,9]);$0.cells[29].setNotes([6,11])
        }
        return result
    }()
}
