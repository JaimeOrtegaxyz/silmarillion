import Foundation
let directory=URL(fileURLWithPath:"build/Sounds")
try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
precondition(Sound.reels != nil)
precondition(Bank.factory.allSatisfy(\.valid) && Set(Bank.factory.map(\.name)).count==Bank.factory.count)
for family in Family.allCases where family != .user {
    var tape=[Float]()
    let sounds=Bank.factory.filter { $0.family==family }
    let length=family == .field ? 4.0:family == .drum ? 1.25:2.0
    for patch in sounds {
        let m=Machine()
        m.load(3)
        m.scale=4;m.room=0.56;m.bpm=120;m.scatter=0
        m.edit(0) { l in
            patch.apply(to:&l)
            l.length=64
            let hits=family == .drum ? [0,3,5] : family == .field ? [0]:[0,6]
            for (j,i) in hits.enumerated() {
                l.set(i,true)
                l.cells[i]=Cell(note:j==0 ? 0:4,velocity:[0.98,0.64,0.88][j])
                if l.canHold { l.cells[i].gate=family == .field ? 19:5.8 }
            }
        }
        m.syncBank();m.mix();m.play()
        let frames=Int(Double(Sound.rate)*length)
        var left=Array(repeating:Float(0),count:frames),right=left
        let start=Date()
        synthRender(m.sound.core,&left,&right,Int32(frames))
        let percent=Date().timeIntervalSince(start)*100/length
        var audio=[Float]()
        var peak=0.0,energy=0.0,side=0.0,mid=0.0
        for n in 0..<frames {
            let fade=min(1,Float(frames-n)/2200)
            audio.append(left[n]*fade);audio.append(right[n]*fade)
            let a=Double(left[n]),b=Double(right[n])
            peak=max(peak,abs(a),abs(b))
            energy+=a*a+b*b;mid+=(a+b)*(a+b);side+=(a-b)*(a-b)
        }
        let rms=sqrt(energy/Double(2*frames))
        print(patch.name.padding(toLength:12,withPad:" ",startingAt:0),String(format:"peak %.3f  RMS %.3f  S/M %.2f  CPU %5.1f%%",peak,rms,sqrt(side/mid),percent))
        precondition(rms.isFinite && rms>0.002 && peak<1 && synthDrops(m.sound.core)==0)
        try Wave.data(audio).write(to:directory.appendingPathComponent(patch.name+".wav"))
        tape+=audio
    }
    try Wave.data(tape).write(to:directory.appendingPathComponent("All "+family.name+".wav"))
}
