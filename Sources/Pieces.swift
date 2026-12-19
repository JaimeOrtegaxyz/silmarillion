import Foundation

// Five playable scores. These use the same slots, notes and automation exposed
// in the editor. No backing tracks or special playback path.
enum Pieces {
    static let first=9
    static let all=[inlet(),blueHour(),afterimage(),balance(),teeth()]
    private static func scene(_ name:String,_ tempo:Int,_ scale:Int,_ key:Int,_ order:[Int],_ bars:[Int],
                              _ room:Double,_ echo:Double,_ swing:Double,_ scatter:Double,
                              _ bank:[[Lane]],_ modes:[Int:Int]=[0:1,1:1,2:1,3:1])->Study {
        var song=Study(name,tempo,bank[0])
        song.variations=bank
        song.scale=scale;song.groove.transpose=key
        song.groove.order=order;song.groove.bars=bars
        song.groove.echo=echo;song.groove.swing=swing;song.groove.padModes=modes
        song.groove.seed=8663;song.groove.cycle=8;song.groove.quantize=0.65
        song.room=room;song.scatter=scatter
        return song
    }
    private static func pad(_ sound:String,_ level:Double,_ steps:Int=32,_ pan:Double=0)->Lane {
        var lane=Lane(bits:0,length:steps,tone:0.5)
        if let kit=Kit.factory.first(where:{$0.name==sound}) { kit.apply(to:&lane) }
        else { Bank.find(sound).apply(to:&lane) }
        lane.voice.gain=level;lane.patch.pan=pan
        return lane
    }

    // An uneven two-bar break, with sliding low notes and spaces for
    // the keys to answer. R carries an independent harmonic clock.
    private static func inlet()->Study {
        var beats=pad("Break",0.8)
        beats.notes([0,3,4,6,7,9,10,11,12,14,15,16,18,20,22,23,25,26,28,29,30,31],
                    [0,2,1,2,0,5,0,1,1,3,2,0,2,1,0,2,0,6,1,4,2,2],
                    [105,54,107,68,89,43,100,32,98,67,41,98,58,102,80,46,89,55,107,41,69,37])
        beats.cells[4].setNotes([1,2]);beats.cells[16].setNotes([0,2])
        beats.cells[20].setNotes([1,5]);beats.cells[25].setNotes([0,2])
        beats.cells[4].nudge=0.064;beats.cells[12].nudge=0.081;beats.cells[20].nudge=0.04
        beats.cells[11].nudge = -0.14;beats.cells[11].decay=0.19
        beats.cells[15].rolls=2;beats.cells[31].rolls=3;beats.cells[31].condition=2
        beats.cells[22].decay=0.27;beats.cells[28].tone=0.53
        beats.cells[9].chance=0.77;beats.cells[29].nudge = -0.21
        beats.patch.pinned=true
        var bass=pad("Hull",0.74)
        bass.notes([0,3,6,7,10,14,16,19,22,25,28,31],[0,7,3,0,0,6,5,9,4,2,2,6],
                   [97,63,64,79,83,71,92,62,83,87,67,63],[2.1,1.4,1.4,1.8,3.6,2.4,2,2.4,1.6,3.5,1.3,1.3])
        bass.tone=0.41;bass.design.drive=0.36
        bass.cells[6].tone=0.51;bass.cells[31].tone=0.55
        bass.automate(.tone,[0:0,6:0.13,10:-0.12,17:0,21:0.18,25:-0.06,31:0.22])
        bass.route=Connection(mode:.duck,input:0,amount:0.62)
        var keys=pad("Wick",0.55,32,0.11)
        keys.design.texture=0.42;keys.design.layer=0.26;keys.design.reel = .metal
        keys.design.width=0.83;keys.design.drift=0.48;keys.design.scan=0.74
        keys.tone=0.39;keys.design.attack=0.11
        keys.stack(2,[7,9,13],0.79,2.5)
        keys.stack(8,[11,14],0.76,1.25)
        keys.stack(13,[6,9,12],0.61,3.0)
        keys.stack(18,[5,9,12],0.82,3.5)
        keys.stack(24,[7,9,11],0.71,1.25)
        keys.stack(27,[6,8,11],0.63,2)
        keys.cells[27].nudge = -0.14
        keys.automate(.pan,[0:-0.26,12:0.18,23:-0.18,28:0.27])
        var field=pad("Littoral",0.51,32,-0.07)
        field.stack(0,[0,4,9],0.87,14)
        field.stack(16,[5,9,12],0.77,7.8)
        field.stack(24,[2,6,11],0.69,7)
        field.automate(.tone,[0:-0.17,10:0.19,16:0,26:0.11,30:-0.13])
        field.route=Connection(mode:.duck,input:0,amount:0.54)
        let a=[beats,bass,keys,field]
        var b=a
        b[0].cells[14].note=6;b[0].cells[30].note=7
        b[0].set(10,false);b[0].set(25,false);b[0].hit(24,0,0.96)
        b[1].rotate(1);b[1].cells[1].note=3;b[1].cells[17].note=2
        b[2].clear()
        b[2].notes([1,4,7,12,13,18,21,23,28,30],[11,14,13,8,9,12,9,7,6,4],[71,53,59,32,76,71,57,88,47,58])
        b[2].cells[12].rolls=2
        b[3].clear()
        b[3].stack(0,[3,7,12],0.84,19)
        b[3].stack(19,[2,6,9],0.81,12)
        var c=a
        c[0].clear();c[0].notes([0,3,7,14,16,20,22,27,29,30],[0,5,2,3,0,4,2,2,5,6],[83,36,46,57,96,74,62,66,38,52])
        c[1].clear();c[1].notes([0,14,16,23],[5,6,3,4],[82,59,85,61],[9,2.5,8,7])
        c[2].rotate(-2);c[2].route=Connection(mode:.reverse,input:3,amount:0.47)
        c[3].voice.gain=0.56;c[3].design.layer=0.71
        var d=b
        d[0].cells[20].rolls=3;d[0].cells[23].note=7;d[0].cells[28].rolls=4
        d[0].cells[28].velocity=0.73
        for i in 29..<32 {d[0].set(i,false)}
        d[1].rotate(-1)
        d[1].automate(.tone,[0:0.11,10:-0.14,22:0.26,28:-0.09])
        d[2].stack(26,[4,7,11],0.67,4)
        d[3]=field
        return scene("Inlet",127,6,2,[0,1,2,0,3],[2,2,2,2],0.53,0.113,0.21,0.066,[a,b,c,d])
    }

    // Long overlaps and freely moving air. Almost all changes take place
    // between the onsets. The four parts rise and recede at different rates.
    private static func blueHour()->Study {
        var low=pad("Keel",0.51,64)
        low.notes([0,21,32,48],[0,4,5,3],[89,67,84,67],[22,13,18,17])
        low.design.response=0.78;low.design.attack=0.57;low.design.layer=0.6
        low.automate(.tone,[0:-0.14,20:0.12,31:-0.19,42:0.16,56:0.0])
        var sky=pad("Daybreak",0.52,64)
        sky.stack(0,[0,4,6,9],0.84,29)
        sky.stack(28,[2,5,9,11],0.61,16)
        sky.stack(45,[3,7,9,12],0.7,18)
        sky.design.attack=0.66;sky.voice.tail=0.74
        sky.automate(.colour,[0:-0.4,24:0.05,40:-0.23,60:0.28])
        sky.automate(.level,[0:0.08,21:0.31,37:0.02,51:0.22,60:0.08])
        var light=pad("Distant",0.39,64,0.14)
        light.notes([11,18,31,52],[4,7,6,5],[64,70,57,69],[6,10,9,8])
        light.design.attack=0.58;light.design.drift=0.29
        light.automate(.pan,[0:-0.38,26:0.4,44:0.22,58:-0.29])
        var air=pad("Shore",0.27,64,-0.18)
        air.notes([4,37],[0,3],[71,79],[24,19])
        air.automate(.tone,[4:-0.22,25:0.17,30:-0.24,44:-0.04,52:0.14,58:-0.26])
        air.automate(.pan,[0:0.32,16:-0.22,50:0.51])
        let a=[low,sky,light,air]
        var b=a
        b[0].cells[0].note=5;b[0].cells[32].note=0
        b[1].clear()
        b[1].stack(0,[2,5,9,12],0.79,35)
        b[1].stack(31,[0,4,8,9],0.64,31)
        b[2]=pad("Vespers",0.42,64)
        b[2].stack(8,[5,9,12],0.78,15)
        b[2].stack(34,[7,11,13],0.82,19)
        b[2].automate(.colour,[0:0,17:0.49,33:-0.14,44:0.12,54:0.52])
        b[3].rotate(19);b[3].voice.gain=0.19
        var c=a
        c[0].clear();c[0].notes([7,26,43],[3,2,0],[61,64,87],[20,18,19])
        c[1].voice.gain=0.37;c[1].rotate(5)
        c[2]=pad("Flare",0.5,64,0.19)
        c[2].stack(3,[9,11,14],0.62,5)
        c[2].stack(16,[7,9,12],0.78,12)
        c[2].stack(35,[6,9,11],0.62,5)
        c[2].stack(47,[4,7,9],0.74,12)
        c[3].route=Connection(mode:.reverse,input:2,amount:0.71)
        var d=b
        d[0].clear();d[0].hit(0,0,0.76,39)
        d[1].clear();d[1].stack(6,[2,4,9,13],0.59,27)
        d[2]=light;d[2].set(52,false);d[2].cells[31].note=4
        d[3]=air;d[3].set(37,false)
        return scene("Blue hour",82,4,-2,[0,1,2,3],[4,4,4,4],0.82,0.087,0,0,[a,b,c,d])
    }

    // One little falling phrase survives a new bass and a disappearing beat.
    private static func afterimage()->Study {
        var drums=pad("Dust",0.74)
        drums.notes([0,2,5,6,9,10,12,14,15,16,18,20,22,25,27,28,31],
                    [0,2,2,0,1,2,0,2,5,0,2,1,2,0,2,1,3],
                    [97,56,34,76,84,44,72,52,41,94,36,77,54,67,33,74,36])
        drums.cells[0].setNotes([0,2]);drums.cells[20].setNotes([1,2])
        drums.cells[9].nudge = -0.19; drums.cells[5].rolls=2
        drums.cells[20].tone=0.44;drums.cells[31].chance=0.61
        var bass=pad("Melt",0.47)
        bass.patch.tune = -12
        bass.notes([0,6,9,14,16,22,25],[0,7,4,6,5,2,3],[85,49,72,57,89,67,78],[5,2,4,2.6,5,2.3,6])
        bass.route=Connection(mode:.duck,input:0,amount:0.59)
        var chords=pad("Louvre",0.5,32,-0.11)
        chords.stack(0,[0,4,8,9],0.81,6)
        chords.stack(7,[4,6,9],0.69,6.5)
        chords.stack(16,[5,7,9,12],0.85,5)
        chords.stack(22,[3,7,9,11],0.78,9)
        chords.design.attack=0.23;chords.voice.tail=0.52
        chords.automate(.tone,[0:-0.12,7:0.07,11:-0.08,18:0.11,24:-0.09,30:0.04])
        var melody=pad("Porcelain",0.44,32,0.15)
        melody.patch.tune=0
        melody.notes([3,6,9,11,16,19,21,24,28],[13,11,9,8,7,12,11,9,7],[67,71,87,41,79,57,65,76,47])
        melody.cells[3].nudge=0.16; melody.cells[11].nudge = -0.11
        melody.cells[28].tone=0.23
        melody.automate(.pan,[0:0.21,14:-0.27,29:0.1])
        let a=[drums,bass,chords,melody]
        var b=a
        b[0].rotate(3);b[0].hit(0,0,0.91);b[0].cells[12].rolls=2
        b[1].cells[0].note=3;b[1].cells[9].note=2;b[1].cells[16].note=0
        b[2].clear()
        b[2].stack(0,[3,5,9,12],0.79,8)
        b[2].stack(9,[2,6,8,13],0.67,5)
        b[2].stack(15,[0,4,7,9],0.84,14)
        b[3].hit(30,6,0.62);b[3].cells[21].note=14;b[3].cells[28].note=4
        var c=b
        c[0].clear()
        c[0].notes([0,3,4,6,10,12,13,15,16,19,20,23,25,26,28,30],
                   [0,2,1,0,5,1,3,2,0,0,1,2,5,0,1,3],
                   [91,49,93,74,66,95,36,37,86,62,77,39,59,77,82,41])
        c[0].cells[25].rolls=3;c[0].cells[10].rolls=2
        c[2]=chords;c[2].design.layer=0.64;c[2].voice.tail=0.68
        c[3].rotate(4);c[3].route=Connection(mode:.reverse,input:2,amount:0.4)
        var d=a
        d[0].clear();d[1].clear()
        d[1].hit(0,0,0.59,12);d[1].hit(16,5,0.54,8)
        d[2].design.attack=0.48;d[2].voice.tail=0.71;d[2].design.layer=0.72
        d[3].voice.tail=0.66;d[3].set(19,false);d[3].set(21,false);d[3].set(24,false)
        return scene("Afterimage",111,4,3,[0,1,0,2,1,3],[2,2,2,2],0.57,0.174,0.29,0.03,[a,b,c,d])
    }
    private static func balance()->Study {
        var pot=pad("Cistern",0.73,27,-0.19)
        pot.notes([0,9,16,21],[2,0,4,1],[96,64,87,57])
        pot.cells[9].nudge=0.3;pot.cells[16].tone=0.52
        var bar=pad("Rivet",0.55,19,0.09)
        bar.notes([3,14],[6,0],[78,57])
        bar.cells[14].nudge = -0.12
        bar.design.response=0.79;bar.automate(.pan,[0:-0.16,12:0.54,17:-0.36])
        var chip=pad("Skitter",0.51,31,-0.18)
        chip.notes([6,23],[0,3],[87,61])
        chip.design.response=0.59;chip.cells[6].tone=0.33
        chip.automate(.tone,[0:0.25,7:-0.36,18:0.04,24:0.29])
        var resonant=pad("Rails",0.49,32)
        resonant.notes([2,17],[0,4],[76,78],[9,12])
        resonant.route=Connection(mode:.follow,input:1,amount:0.83)
        resonant.automate(.colour,[0:-0.15,10:0.12,18:-0.53,29:0.19])
        let a=[pot,bar,chip,resonant]
        var b=a
        b[0].rotate(6);b[0].patch.tune = -11;b[0].cells[6].rolls=2
        b[1].design.response=0.44;b[1].rotate(-2);b[1].hit(9,2,0.64)
        b[2].design.play = .hit;b[2].voice.rule=1;b[2].voice.source=0;b[2].voice.delay=2
        b[3].route=Connection(mode:.reverse,input:0,amount:0.62)
        var c=b
        c[0]=pad("Ceramic",0.77,16)
        c[0].notes([0,4,6,10,12,14,15],[0,1,0,0,3,1,4],[92,71,63,87,72,62,53])
        c[1].design.response=0.91;c[1].voice.gain=0.47
        c[2].rotate(4)
        c[3].route=Connection(mode:.ring,input:1,amount:0.77)
        var d=a
        d[0].set(9,false);d[0].set(21,false)
        d[1].design.play = .hit;d[1].voice.tail=0.76;d[1].patch.tune=12
        d[2].voice.gain=0.31;d[2].set(23,false);d[2].design.response=0.94
        d[3].route=Connection(mode:.off);d[3].voice.gain=0.31
        return scene("Balance",104,3,-1,[0,1,2,3],[3,3,2,2],0.65,0.071,0,0,[a,b,c,d])
    }
    private static func teeth()->Study {
        var blows=pad("Depot",0.76)
        blows.notes([0,1,3,4,7,8,10,12,13,14,15,16,19,20,21,23,25,26,28,29,31],
                    [0,2,0,1,5,0,4,1,6,3,0,0,2,4,0,1,0,2,1,0,5],
                    [103,51,77,99,69,97,68,87,47,34,61,88,48,94,83,53,84,51,106,81,74])
        blows.cells[10].setNotes([4,0]);blows.cells[28].setNotes([1,5])
        blows.cells[4].rolls=3;blows.cells[4].velocity=0.83;blows.cells[13].nudge = -0.31
        blows.cells[16].tone=0.69;blows.cells[19].rolls=5;blows.cells[28].nudge=0.1
        var flex=pad("Weld",0.53)
        flex.notes([0,4,6,10,13,16,18,20,25,28,30],[0,5,1,6,2,1,9,4,0,2,1],
                   [82,58,74,88,62,86,67,76,94,57,75],[3.5,0.8,5,1.5,1,3,3,4,3.8,1.4,1.9])
        flex.automate(.tone,[0:-0.11,5:0.21,8:-0.13,13:0.41,17:-0.22,20:0.04,23:0.57,28:-0.15])
        flex.automate(.colour,[0:0.1,6:-0.41,13:0.23,21:-0.24,24:0.34,29:0])
        flex.route=Connection(mode:.duck,input:0,amount:0.41)
        var burst=pad("Circuit",0.6,13,0.09)
        burst.notes([1,3,5,6,9,11],[7,5,4,3,1,2],[74,97,33,64,82,48])
        burst.cells[5].chance=0.63;burst.cells[9].rolls=4;burst.cells[11].condition=1
        burst.voice.rule=2;burst.voice.source=0
        burst.automate(.pan,[0:0.32,4:-0.52,8:-0.17,11:0.17])
        var tear=pad("Silt",0.45,23,-0.14)
        tear.notes([2,9,13,20],[2,0,8,3],[86,57,83,54],[4.2,2.1,5,2])
        tear.route=Connection(mode:.reverse,input:0,amount:0.53)
        tear.automate(.level,[0:0.29,8:0.02,12:0.43,20:0])
        let a=[blows,flex,burst,tear]
        var b=a
        b[0].rotate(3);b[0].hit(0,0,0.93);b[0].hit(9,7,0.66)
        b[1].rotate(5);b[1].patch.tune = -12;b[1].route=Connection(mode:.ring,input:0,amount:0.68)
        b[2].voice.rule=1;b[2].voice.delay=3;b[2].voice.gain=0.43
        b[3].length=17;b[3].design.layer=0.53;b[3].route=Connection(mode:.follow,input:2,amount:0.69)
        var c=a
        c[0].clear();c[0].notes([0,5,12,16,22,26],[0,5,1,0,0,4],[98,64,97,84,76,57])
        c[1].clear();c[1].notes([0,13,16,18,22],[0,7,0,2,1],[94,57,81,68,74],[10,2,3,4.5,6])
        c[1].automate(.tone,[0:0.01,9:0.37,14:-0.21,20:0.57,28:-0.26])
        c[2].clear();c[2].hit(9,2,0.47)
        c[3].route=Connection(mode:.reverse,input:1,amount:0.77)
        var d=b
        d[0]=blows;d[0].cells[26].rolls=7
        d[1]=flex;d[1].cells[25].note=10
        d[2].rotate(2);d[2].voice.gain=0.53
        d[3].route=Connection(mode:.ring,input:1,amount:0.8)
        for i in 28..<32 { d[0].set(i,false);d[1].set(i,false) }
        return scene("Teeth",164,3,4,[0,1,2,0,3],[2,2,2,2],0.32,0.097,0.13,0.28,[a,b,c,d])
    }
}

extension Lane {
    mutating func notes(_ steps:[Int],_ keys:[Int],_ velocity:[Int],_ lengths:[Double]=[]) {
        for (j,i) in steps.enumerated() {
            hit(i,keys[j],Double(velocity[j])/100,lengths.isEmpty ? nil:lengths[j])
        }
    }
    mutating func hit(_ i:Int,_ key:Int,_ force:Double,_ span:Double?=nil) {
        set(i,true)
        cells[i]=Cell(note:key,velocity:force,gate:span)
    }
    mutating func stack(_ i:Int,_ chord:[Int],_ force:Double,_ span:Double) {
        hit(i,chord[0],force,span)
        cells[i].setNotes(chord)
    }
    mutating func automate(_ axis:Motion,_ points:[Int:Double]) {
        removeCurve(axis)
        for (n,value) in points { point(axis,n,value) }
    }
}
