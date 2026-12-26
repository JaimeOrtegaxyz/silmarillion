// Offline lesson renderer. No audio device, screen recording, network or personal files.
import AppKit

_ = NSApplication.shared
NSApp.appearance = NSAppearance(named:.aqua)
final class CourseSurface: Surface { override var now: Double { stillTime ?? 0 } }
let args=CommandLine.arguments
let chapter=Int(args[1])!, root=URL(fileURLWithPath:args[2],isDirectory:true)
let check=args.contains("--check")
let fps=24, rate=Sound.rate, block=rate/fps
func number(_ n:Int)->String { String(format:"%02d",n) }
func file(_ name:String)->URL { root.appendingPathComponent(name) }
let script=try String(contentsOfFile:"Video/Course/"+number(chapter)+".txt",encoding:.utf8).components(separatedBy:"\n").filter{!$0.isEmpty}
let heading=String(script[0].dropFirst(2)), lessons=script.dropFirst().map{$0.components(separatedBy:"|")}
let duration=lessons.count*20
let v=CourseSurface(frame:CGRect(x:0,y:0,width:1180,height:724)), m=v.m
let width=1920,height=1080
let cg=CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:width*4,
    space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue)!
cg.translateBy(x:0,y:1080);cg.scaleBy(x:1,y:-1)
let graphics=NSGraphicsContext(cgContext:cg,flipped:true)
var time=0.0, tick=0
var shots=[Int:[[String]]]()
for (index,row) in lessons.enumerated() {
    precondition(row.count==5)
    for item in row[4].split(separator:";") {
        let parts=item.split(separator:" ").map(String.init)
        let moment=Double(parts[0])!
        precondition(moment>=0 && moment<20)
        let frame=index*20*fps+Int((moment*Double(fps)).rounded())
        shots[frame,default:[]].append(Array(parts.dropFirst()))
    }
}
var fingers=[Int:(start:Double,duration:Double,x:Double,y:Double,dx:Double,dy:Double)]()
var activeKeys=[Int:Double](), chords=[Int]()
var marker:Action?, markerAt = -9.0, cellY=0.5, menuRow:Int?
var takeStart:Int?, libraryIndex:Int?, sourceMix:Int?, mixStart=0
var buses=[[Float]]()
let exports=["Mix","01 Q","02 W","03 E","04 R","05 Return"]
func durationFrames(_ seconds:Double)->Int { Int((seconds*Double(fps)).rounded()) }
func message(_ text:String) { v.changed(text) }
func mark(_ action:Action,_ fraction:Double=0.5) {marker=action;markerAt=time;cellY=fraction;menuRow=nil}
func playing(_ on:Bool) {if m.playing != on {m.play()}}
func restore(_ n:Int) throws {
    playing(false);v.dismissMenu();v.resetInput();v.onStage=false;v.track=false;v.widePad=false
    let p=try Pattern.read(file(number(n)+".json"));try p.restore(m)
    v.selected=0;v.editor = .steps;v.rowKeys=true;v.inspectorTab=0;v.page=0;v.upper=false;v.history=[];v.future=[]
    message("Opened chapter "+number(n)+"  ·  "+m.name)
}
func save(_ name:String) throws {
    let dest=file(name+".json")
    precondition(!FileManager.default.fileExists(atPath:dest.path),"Refusing to replace \(dest.path)")
    try Pattern(m).write(dest)
    let reopened=Machine();try Pattern.read(dest).restore(reopened)
    precondition(reopened.bank==m.bank && reopened.groove.order==m.groove.order && reopened.bpm==m.bpm)
}
func nextFrame(_ frame:Int) throws {
    tick=frame;time=Double(frame)/Double(fps);v.stillTime=time
    for (id,f) in fingers {
        let u=min(1,max(0,(time-f.start)/f.duration))
        if u>=1-1e-8 {m.end(id);fingers[id]=nil}
        else {let k=u*u*(3-2*u);m.move(id,f.x+f.dx*k,f.y+f.dy*k)}
    }
    for (key,end) in activeKeys where end<=time {v.keyboard(false,key);activeKeys[key]=nil}
    if let commands=shots[frame] {
        for command in commands {try perform(command)}
    }
    m.update(time)
    if v.follow && m.playing {let lane=m.lanes[v.selected];v.page=lane.length>16 ? lane.index(Int(m.position),m.origin)/16:m.partBar%4}
    if time>v.noticeUntil {v.notice=""}
    synthRender(m.sound.core,&l,&r,Int32(block))
    for i in 0..<4 {
        let hits=synthHit(m.sound.core,Int32(i))
        if hits != v.counts[i] {v.counts[i]=hits;v.last[i]=time;v.scopeUntil=time+2}
    }
    if !check {
        let take=v.selectedTake
        for i in 0..<block {
            var a=l[i],b=r[i]
            if let start=takeStart,let take {
                let range=v.cut ?? 0..<take.frames
                let j=2*(range.lowerBound+((frame-start)*block+i)%range.count)
                a=take.samples[j];b=take.samples[j+1]
            } else if let n=sourceMix {
                let j=2*(((frame-mixStart)*block+i)%(buses[0].count/2))
                a=0;b=0
                for k in (n==0 ? 0:1)...n {a+=buses[k][j];b+=buses[k][j+1]}
            }
            audio.append(a);audio.append(b)
        }
    }
    if !check || shots[frame] != nil || frame%(4*fps)==0 {try autoreleasepool {try drawLesson()}}
}
var l=[Float](repeating:0,count:block), r=l, audio=[Float]()
try m.sound.enableMemory(seconds:24)
if chapter>=3 {try restore(chapter-1)}
if !check {audio.reserveCapacity(2*rate*duration)}
for frame in 0..<(duration*fps) {try nextFrame(frame)}
precondition(synthDrops(m.sound.core)==0 && !m.recording && v.browser==nil && v.picker==nil && fingers.isEmpty)
if chapter==3 {precondition(m.lanes[0].count==10 && m.bpm==120 && m.lanes.dropFirst().allSatisfy{$0.count==0})}
if chapter==4 {precondition(m.lanes.allSatisfy{$0.count>0} && m.lanes[1].length==32)}
if chapter>=9 {precondition(m.totalBars==16 && m.groove.order==[1,0,2,0,3] && m.chain)}
try save(number(chapter))
if !check {try Wave.data(audio).write(to:file(number(chapter)+".wav"),options:.withoutOverwriting)}
FileHandle.standardError.write(Data("\(chapter)  \(heading): \(duration)s, \(shots.count) timed edits, sketch verified\n".utf8))
