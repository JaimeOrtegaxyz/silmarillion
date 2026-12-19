import Foundation

struct Study {
    let name:String
    let tempo:Int
    let lanes:[Lane]
    var variations:[[Lane]]?
    var scale=0
    var groove=Groove()
    var scatter=0.43
    var room=0.32

    init(_ name:String,_ bpm:Int,_ rows:[Lane]) {
        self.name=name; tempo=bpm; lanes=rows
    }
}

extension Machine {
    static let forms=["Copy","Thin out","Interlock","Build","Displace","Reverse","Crossfade","Resolve"]
    static func variation(_ original:[Lane],_ form:Int,other:[Lane]? = nil) -> [Lane] {
        var v=original
        guard original.contains(where:{ $0.count>0 }) || form==6 else { return v }
        switch form {
        case 1:
            for k in 1...3 {
                for (n,i) in (0..<v[k].length).filter({original[k].has($0)}).enumerated() where n%2==1 {
                    v[k].set(i,false)
                }
                v[k].voice.tail=min(1,v[k].voice.tail+0.13)
            }
        case 2:
            v[2].rotate(1)
            v[2].voice.rule=2; v[2].voice.source=0; v[2].voice.delay=0
            v[3].voice.rule=1; v[3].voice.source=1; v[3].voice.delay=3
            v[3].voice.contour=2
        case 3:
            for i in [2,3] {
                let n=v[i].length
                v[i].bits |= Lane.rhythm(length:n,pulses:min(n,i==2 ? 7:3),offset:1)
                v[i].voice.tail=max(0.12,v[i].voice.tail-0.16)
            }
            v[1].voice.rule=1; v[1].voice.source=0; v[1].voice.delay=3
            v[3].voice.contour=1
        case 4: for i in 1...3 { v[i].rotate(i%2==1 ? i:-2) }
        case 5:
            for i in v.indices {
                for j in 0..<v[i].length {
                    let reverse=v[i].length-1-j
                    v[i].set(j,original[i].has(reverse))
                    v[i].cells[j]=original[i].cells[reverse]
                }
            }
        case 6:
            if let b=other {
                for i in v.indices {
                    for j in 0..<v[i].length where (j*7+i*5)%16<8 {
                        let src=j%b[i].length
                        v[i].set(j,b[i].has(src))
                        v[i].cells[j]=b[i].cells[src]
                    }
                    v[i].tone=(v[i].tone+b[i].tone)/2
                }
            }
        case 7:
            for i in v.indices {
                v[i].rotate(-original[i].shift)
                v[i].voice.rule=0
                for j in 0..<v[i].length {
                    v[i].cells[j].nudge=0
                    v[i].cells[j].chance=1
                    v[i].cells[j].rolls=1
                    v[i].cells[j].condition=0
                }
            }
        default: break
        }
        for i in v.indices where original[i].patch.pinned { v[i]=original[i] }
        return v
    }
    static func sections(_ base:[Lane])->[[Lane]] { (0..<4).map { variation(base,$0) } }
    func derive(_ form:Int,from origin:Int?=nil) {
        let n=origin ?? section, dest=(n+1)%4
        bank[dest]=Self.variation(bank[n],form,other:bank[dest])
        groove.bars[dest]=groove.bars[n]
        shiftPart(dest,degreeShift(n))
        for i in 0..<4 { sound.sendLane(bank[dest][i],4*dest+i) }
        syncForm()
        edited=true
        launch(dest)
    }

    // Preserve the original file indices, including Empty at index 3.
    static let presets:[Study] = [
        Study("Dislocate",112,[Lane(bits:0x0491,length:16,tone:0.38),Lane(bits:0x1090,length:16,tone:0.62),
                               Lane(bits:0x2525,length:15,tone:0.26),Lane(bits:0x0421,length:11,tone:0.71)]),
        Study("Fold",138,[Lane(bits:0x0521,length:13,tone:0.21),Lane(bits:0x1010,length:16,tone:0.86),
                         Lane(bits:0x0055,length:7,tone:0.48),Lane(bits:0x090a,length:12,tone:0.34)]),
        Study("Lattice",88,[Lane(bits:0x0401,length:16,tone:0.73),Lane(bits:0x0104,length:12,tone:0.25),
                           Lane(bits:0x0089,length:9,tone:0.71),Lane(bits:0x2491,length:14,tone:0.86)]),
        Study("Empty",112,Array(repeating:Lane(bits:0,length:16,tone:0.5),count:4)),
        counterpoint(), longForm(), shuffle(), fractures(), drift()
    ] + Pieces.all

    private static func part(_ instrument:Timbre,_ length:Int,_ steps:[Int],_ notes:[Int],
                             _ tone:Double,_ decay:Double,_ gain:Double,_ colour:Double=0.5,
                             pan:Double=0,tune:Int=0) -> Lane {
        var l=Lane(bits:0,length:length,tone:tone)
        l.patch.sound=instrument; l.patch.colour=colour; l.patch.tune=tune; l.patch.pan=pan
        l.voice.gain=gain; l.voice.tail=decay
        for (i,n) in steps.enumerated() {
            l.set(n,true)
            if !notes.isEmpty { l.cells[n].note=notes[i%notes.count] }
            l.cells[n].velocity=[1.0,0.71,0.85,0.61,0.89,0.76][i%6]
        }
        return l
    }
    private static func counterpoint() -> Study {
        var k=part(.kick,16,[0,6,10,15],[],0.27,0.37,0.86,0.36)
        k.patch.pinned=true; k.cells[15].condition=2
        var s=part(.snare,16,[3,4,11,12,14],[],0.67,0.35,0.74,0.83,pan:-0.08)
        s.cells[3]=Cell(velocity:0.22,tone:0.3,decay:0.18,nudge:-0.06,chance:0.68)
        s.cells[4].velocity=1; s.cells[12].velocity=1
        s.cells[11].velocity=0.36; s.cells[14].rolls=3; s.cells[14].chance=0.42
        var b=part(.bass,32,[0,3,7,10,13,16,19,22,26,29,31],[0,7,2,0,4,0,7,6,3,2,1],0.41,0.35,0.76,0.34)
        b.cells[7].tone=0.85; b.cells[10].decay=0.2; b.cells[26].tone=0.14
        var p=part(.pluck,15,[1,5,7,12,14],[9,11,7,6,4],0.66,0.44,0.61,0.37,pan:0.16)
        p.cells[5].rolls=2; p.cells[7].nudge=0.16; p.cells[14].chance=0.56
        let a=[k,s,b,p]
        var v=sections(a)
        v[1][2]=b; v[1][2].rotate(2)
        v[2][2]=b; v[2][2].patch.tune = -5
        v[2][3].patch.sound = .fm; v[2][3].tone=0.29
        v[3][3].patch.tune = -12
        var work=Study("Latch",126,a)
        work.variations=v; work.scale=6; work.scatter=0.23; work.room=0.36
        work.groove.swing=0.24; work.groove.echo=0.17; work.groove.cycle=2
        work.groove.padModes=[2:1,3:1]
        return work
    }
    private static func longForm() -> Study {
        let bed=part(.cloud,64,[0,22,32,50],[0,3,5,2],0.64,0.86,0.72,0.88)
        let bass=part(.bass,32,[0,15,22],[0,2,3],0.12,0.85,0.57,0.74,tune:-12)
        var bell=part(.pluck,13,[0,6,10],[12,9,7],0.7,0.66,0.5,0.76,pan:0.27)
        bell.cells[6].chance=0.5; bell.cells[10].nudge = -0.16
        let dust=part(.dust,21,[2,13],[7,4],0.24,0.72,0.28,0.38,pan:-0.31)
        let a=[bed,bass,bell,dust]
        var v=sections(a)
        v[1][0].rotate(8); v[2][2].patch.tune=5; v[2][0].patch.tune=5
        v[3]=variation(a,5); v[3][1].voice.muted=true
        var work=Study("Low water",74,a)
        work.variations=v; work.scale=4; work.scatter=0.12; work.room=0.77
        work.groove.echo=0.31; work.groove.feedback=0.56; work.groove.playMode=1
        work.groove.degrees=[0,2,-2,0]
        work.groove.transpose = -2; work.groove.cycle=8
        return work
    }
    private static func shuffle() -> Study {
        var kick=part(.kick,16,[0,4,8,12],[],0.12,0.43,0.83,0.26)
        kick.patch.pinned=true
        let metal=part(.metal,16,[2,3,6,9,10,14,15],[],0.6,0.27,0.45,0.43,pan:-0.23)
        var bass=part(.bass,16,[2,5,7,10,12,14],[0,2,6,7,4,2],0.46,0.49,0.78,0.64)
        bass.cells[7].tone=0.83; bass.cells[10].tone=0.13
        let chord=part(.cloud,16,[3,11],[0,3],0.79,0.28,0.75,0.11,pan:0.19,tune:12)
        var work=Study("Pressure",119,[kick,metal,bass,chord])
        work.scale=6; work.scatter=0.12; work.room=0.25
        work.groove.echo=0.24; work.groove.swing=0.42; work.groove.transpose=3
        work.groove.padModes=[2:1,3:1]
        return work
    }
    private static func fractures() -> Study {
        var k=part(.kick,16,[0,1,7,10,14],[],0.68,0.21,0.82,0.88)
        k.cells[1].velocity=0.43; k.cells[14].nudge = -0.21
        var s=part(.snare,16,[4,6,9,12,15],[],0.87,0.33,0.7,0.94)
        s.cells[6].rolls=6; s.cells[9].chance=0.46; s.cells[12].nudge=0.17
        s.cells[15].condition=2
        var hat=part(.metal,11,[0,2,4,7,9],[],0.3,0.25,0.62,0.59)
        hat.cells[2].rolls=2; hat.cells[9].rolls=4
        hat.voice.rule=2; hat.voice.source=0
        var fm=part(.fm,17,[1,2,4,7,13,16],[5,1,3,0,8,12],0.83,0.31,0.74,0.91,tune:-12)
        fm.cells[13].tone=0.2; fm.cells[16].rolls=3
        var work=Study("Shear",158,[k,s,hat,fm])
        work.scale=3; work.scatter=0.65; work.groove.echo=0.15; work.groove.cycle=0
        work.groove.quantize=0.3; work.groove.padModes=[3:1]
        return work
    }
    private static func drift() -> Study {
        let p=part(.pluck,7,[0,3,5],[0,6,9],0.72,0.33,0.74,0.15,pan:-0.36)
        let q=part(.pluck,9,[1,4,7],[7,9,6],0.62,0.38,0.64,0.82,pan:0.37)
        let b=part(.bass,16,[0,8],[0,4],0.21,0.48,0.72,0.2)
        let h=part(.fm,13,[3,9],[11,7],0.24,0.57,0.47,0.22)
        var work=Study("Parallels",106,[p,q,b,h])
        work.scale=5; work.scatter=0.08; work.room=0.53
        work.groove.echo=0.13; work.groove.playMode=2
        return work
    }
}
