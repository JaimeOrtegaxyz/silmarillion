import Foundation
let fm=FileManager.default
let root=URL(fileURLWithPath:"build/Studies")
try fm.createDirectory(at:root,withIntermediateDirectories:true)
let full=CommandLine.arguments.contains("--all")
for i in Array(Pieces.first..<Machine.presets.count)+(full ? [4,5,6,7,8,0]:[]) {
    let m=Machine()
    m.load(i)
    let url=root.appendingPathComponent(Machine.presets[i].name)
    try fm.createDirectory(at:url,withIntermediateDirectories:true)
    let bounce=Bounce(pattern:Pattern(m),bars:i>=Pieces.first ? m.totalBars:8,arrangement:true)
    try bounce.render(into:url)
    let mix=try Data(contentsOf:url.appendingPathComponent("Mix.wav"))
    print("Rendered",Machine.presets[i].name,bounce.frames,mix.count)
}

if !full { exit(0) }

// A worked sketch built entirely from the instrument. Catch a syncopated
// snare/metal performance, cut it, change tempo and play it as a fourth voice.
let source=Machine()
source.load(7)
source.bpm=148
source.scatter=0.32
source.groove.echo=0.10
source.room=0.27
source.syncGroove();source.mix()
source.edit(0) { $0.voice.muted=true }
source.edit(2) { l in
    l.voice.rule=0; l.voice.gain=0.58
    l.patch.tune = -4; l.tone=0.6
}
source.edit(3) { l in
    l.voice.gain=0.42; l.tone=0.33; l.voice.tail=0.29
    l.patch.tune=0; l.cells[1].rolls=2
}
try source.sound.enableMemory(seconds:6)
source.play()
var l=[Float](repeating:0,count:512),r=l
for frame in 0..<322 {
    if frame==172 { source.start("live",1,0.14,0.58,0) }
    if frame==189 { source.end("live") }
    if frame==256 { source.freeze(true) }
    if frame==267 { source.freeze(false) }
    synthRender(source.sound.core,&l,&r,512)
}
let take=try Take.catchRecent(source,bars:1,title:"Copper · original break",throughNow:false)
let project=Machine()
project.load(4)
project.title="Copper"
project.bpm=132;project.groove.swing=0.14;project.scatter=0.21
project.groove.seed=7482;project.groove.echo=0.21
project.groove.feedback=0.51;project.groove.cycle=8;project.groove.transpose=1
project.room=0.42
try project.use(take.clip(),on:1)
project.chop(1,bars:1)
project.edit(1) { l in
    l.voice.gain=0.93;l.tone=0.84;l.patch.tune=1
    let order=[0,7,3,2,4,6,11,5,8,6,7,14,4,2,10,15]
    for i in 0..<16 {
        l.cells[i].note=order[i]
        if [0,1,8,14].contains(i) { l.set(i,false) }
        if i==10 { l.cells[i].rolls=3;l.cells[i].condition=2 }
        if i==15 { l.cells[i].rolls=2 }
    }
}
project.edit(2) { l in
    l.patch.tune = -2;l.tone=0.18
    l.voice.gain=0.67;l.patch.colour=0.28
    l.cells[7].tone=0.47
    l.cells[26].tone=0.29
    l.cells[13].decay=0.68
}
project.edit(3) { l in
    l.patch.colour=0.23;l.voice.tail=0.65;l.voice.gain=0.51
    l.set(14,false);l.cells[5].chance=0.55
    l.cells[12].tone=0.28
}
var bank=Array(repeating:project.lanes,count:4)
bank[1][1].rotate(3)
bank[1][1].patch.tune=5
bank[1][2].rotate(2)
bank[1][3].voice.rule=1; bank[1][3].voice.source=0;bank[1][3].voice.delay=3
bank[1][3].voice.contour=2
bank[1][3].voice.tail=0.33
bank[1][3].patch.sound = .fm
bank[1][3].tone=0.35
bank[2][0].bits=0x401
bank[2][1].patch.fitBars=2
bank[2][1].patch.reverse=true
bank[2][1].bits=0x4452
bank[2][2].tone=0.24
bank[2][2].voice.gain=0.49
bank[2][3]=Machine.presets[5].lanes[0]
bank[2][3].repeatTo(32)
bank[2][3].voice.tail=0.58
bank[3][0].bits=0x84c9
bank[3][1].bits=0xfff7
bank[3][1].cells[14]=Cell(note:6,velocity:0.63,rolls:3)
bank[3][1].cells[15].rolls=5
bank[3][2].voice.tail=0.5
bank[3][3].rotate(5)
bank[3][3].voice.gain=0.65
project.bank=bank
project.groove.order=[0,1,0,2,3,1]
project.groove.degrees=[0,0,2,0]
project.groove.padModes=[1:1,2:1,3:1]
project.setChain(true)
project.syncBank();project.mix()
let dest=root.appendingPathComponent("Copper")
try fm.createDirectory(at:dest,withIntermediateDirectories:true)
let copper=Bounce(pattern:Pattern(project),bars:project.totalBars,arrangement:true)
try copper.render(into:dest)
print("Resampled Copper",copper.frames,"frames")
