import Foundation

enum Articulation:Int,Codable,CaseIterable {
    case hit, hold, glide, bounce, swarm
    var name:String { ["Hit","Hold","Glide","Bounce","Swarm"][rawValue] }
    var gated:Bool { self == .hold || self == .glide }
    var parameter:String { ["","Gate","Slide","Elasticity","Density"][rawValue] }
    var help:String {
        ["One stroke. The tail rings out.",
         "Sustain until you lift. Gate sets the written length.",
         "Overlapping notes bend into each other. Slide sets the travel time.",
         "One touch starts a series of accelerating, fading impacts.",
         "One touch scatters a cluster. Drift widens the pitch range."][rawValue]
    }
}
enum Harmony:Int,Codable,CaseIterable {
    case single, fifth, triad, ninth, open, close, octaves
    var name:String { ["One note","Fifth","Triad","Ninth","Open","Cluster","Octaves"][rawValue] }
}
enum Coupling:Int,Codable,CaseIterable {
    case off, duck, follow, ring, reverse
    var name:String { ["Off","Duck","Follow","Ring mod","Rewind"][rawValue] }
    var help:String {
        ["The pad plays independently.","Dip this pad when the input gets loud.",
         "Open this pad with the other pad’s volume.",
         "Multiply both waveforms to create new frequencies.",
         "Let this pad play reversed fragments of the input."][rawValue]
    }
}
enum Material:Int,CaseIterable,Codable {
    case strings, vapour, metal, cinders, motor, debris
    var name:String { ["Strings","Vapour","Scrap","Cinders","Motor","Debris"][rawValue] }
}
struct Design:Codable,Equatable {
    var play=Articulation.hit
    var harmony=Harmony.single
    var attack=0.0, texture=0.46, drift=0.32, width=0.55
    var space=0.44, drive=0.14, gate=4.0, response=0.52
    var reel=Material.strings, layer=0.0, scan=0.5, window=0.58
    var valid:Bool {
        [attack,texture,drift,width,space,drive,response,layer,scan,window].allSatisfy { (0...1).contains($0) }
        && (0.125...64).contains(gate)
    }
}
struct Connection:Codable,Equatable {
    var mode=Coupling.off
    var input=0
    var amount=0.65
    var valid:Bool { (0..<4).contains(input) && (0...1).contains(amount) }
}

enum Motion:Int,CaseIterable {
    case tone,colour,level,pan
    var name:String { ["Tone","Colour","Level","Pan"][rawValue] }
    var range:ClosedRange<Double> { self == .level ? 0...1 : -1...1 }
}
extension Lane {
    var design:Design {
        get { patch.design ?? Design() }
        set { patch.design=newValue }
    }
    var route:Connection {
        get { connection ?? Connection() }
        set { connection=newValue.mode == .off ? nil:newValue }
    }
    var isNative:Bool { patch.sound?.native ?? false }
    var canHold:Bool { isNative && patch.kit==nil && design.play.gated }
    var motionValid:Bool {
        motion?.allSatisfy { axis,points in
            guard let m=Motion(rawValue:axis) else { return false }
            return points.allSatisfy { (0..<64).contains($0.key) && m.range.contains($0.value) }
        } ?? true
    }
    mutating func point(_ axis:Motion,_ index:Int,_ value:Double?) {
        var values=motion ?? [:]
        var points=values[axis.rawValue] ?? [:]
        points[index]=value.map { max(axis.range.lowerBound,min(1,$0)) }
        values[axis.rawValue]=points.isEmpty ? nil:points
        motion=values.isEmpty ? nil:values
    }
    mutating func removeCurve(_ axis:Motion) {
        motion?[axis.rawValue]=nil
        if motion?.isEmpty==true { motion=nil }
    }
    // Join the last breakpoint to the first through the loop boundary. An
    // empty step is still a place where a sound can move, breathe or disappear.
    func curve(_ axis:Motion)->[Double] {
        var result=Array(repeating:0.0,count:length)
        guard let points=motion?[axis.rawValue] else { return result }
        let keys=points.keys.filter { $0<length }.sorted()
        for (j,a) in keys.enumerated() {
            let b=j+1<keys.count ? keys[j+1]:keys[0]+length
            let left=points[a]!,right=points[b%length]!
            for i in a..<b { result[i%length]=left+(right-left)*Double(i-a)/Double(b-a) }
        }
        return result
    }
    func writeMotion(into cells:UnsafeMutableBufferPointer<GridCell>) {
        guard isNative,let motion else {return}
        for axis in Motion.allCases where motion[axis.rawValue] != nil {
            let points=curve(axis)
            for i in 0..<length {
                let n=Float(points[i])
                switch axis {
                case .tone:cells[i].shade=n
                case .colour:cells[i].shape=n
                case .level:cells[i].level=n
                case .pan:cells[i].place=n
                }
            }
        }
    }
}
extension Cell {
    var degrees:[Int] {
        var notes=note.map { [$0] } ?? []
        if let stack {
            for n in 0..<16 where (stack & (1<<n)) != 0 && note != n { notes.append(n) }
        }
        return notes
    }
    mutating func setNotes(_ values:[Int]) {
        let list=values.filter { (0..<16).contains($0) }.prefix(4)
        note=list.first
        stack=list.count>1 ? list.dropFirst().reduce(UInt16(0)) { $0 | (1 << $1) }:nil
    }
}

