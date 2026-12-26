import AppKit

private let dark=NSColor(0x11151c), ink=NSColor(0xf7f8f5), secondaryInk=NSColor(0xb9c2cf)
private let blue=NSColor(0x9bb7ff), orange=NSColor(0xff9b6d), bar=NSColor(0x313a49)
private let frameBox=CGRect(x:48,y:104,width:1320,height:1320.0*724/1180)
private func smooth(_ x:Double)->Double {let t=max(0,min(x,1));return t*t*(3-2*t)}
private func lines(_ text:String, _ size:Double, _ width:Double, _ strong:Bool)->[String] {
    var parts=[String](),line=""
    for word in text.split(separator:" ") {
        let candidate=line.isEmpty ? String(word):line+" "+word
        if measure(candidate,size,strong)>width && !line.isEmpty {parts.append(line);line=String(word)} else {line=candidate}
    }
    if !line.isEmpty {parts.append(line)}
    return parts
}
private func glow(_ t:Action)->CGRect? {
    if let index=menuRow, let menu=v.picker {return menu.row(index)}
    guard let r=v.targets.last(where:{$0.action==t})?.rect else {return nil}
    switch t {
    case .pitch:return CGRect(x:r.minX,y:r.maxY-r.height*(cellY+0.0625),width:r.width,height:r.height/8)
    case .shape:return CGRect(x:r.minX+1,y:r.maxY-r.height*cellY-10,width:r.width-2,height:20)
    case .pad: return nil
    default:return r
    }
}
private var pointer=CGPoint(x:470,y:250),from=CGPoint.zero,seen = -1.0
private func highlight() {
    let age=time-markerAt
    guard age<2.8,let target=marker,let rect=glow(target),!v.help else{return}
    if markerAt != seen {from=pointer;seen=markerAt}
    let alpha=1-smooth((age-1.8)/0.75), t=smooth(age/0.27)
    let p=CGPoint(x:rect.midX,y:rect.midY)
    if hypot(p.x-from.x,p.y-from.y)>510 {from=CGPoint(x:p.x+33,y:p.y+24)}
    pointer=CGPoint(x:from.x+(p.x-from.x)*t,y:from.y+(p.y-from.y)*t-14*sin(t * .pi))
    let path=NSBezierPath(roundedRect:rect.insetBy(dx:-2,dy:-2),xRadius:5,yRadius:5)
    path.lineWidth=2.3;NSColor(0xf06c36).alpha(alpha).setStroke();path.stroke()
    if age<0.75 {
        let radius=8+22*smooth(age/0.75)
        let ring=NSBezierPath(ovalIn:CGRect(x:p.x-radius,y:p.y-radius,width:2*radius,height:2*radius))
        ring.lineWidth=2;NSColor(0xf06c36).alpha(1-age/0.75).setStroke();ring.stroke()
    }
    let offsets:[(Double,Double)]=[(0,0),(1,24),(7,18),(12,29),(17,27),(12,16),(21,16)]
    let pts=offsets.map{CGPoint(x:pointer.x+$0.0,y:pointer.y+$0.1)}
    pen(pts,white.alpha(alpha),3.4,closed:true);polygon(pts,dark.alpha(alpha))
}
private var zoom=1.0,pan=0.0
private func screen() {
    let editor = v.editor == .notes || v.editor == .motion || v.editor == .shape || v.editor == .form || v.editor == .design || v.editor == .takes
    let wide = v.picker != nil || v.browser != nil || v.onStage || v.help || chapter<=2 || (time-markerAt<4 && sideControl(marker))
    let goal = editor && !wide ? 1.32 : 1.0
    zoom+=(goal-zoom)*0.18
    if abs(goal-zoom)<0.001 {zoom=goal}
    let scale=frameBox.width/1180*zoom
    cg.saveGState();NSBezierPath(roundedRect:frameBox,xRadius:15,yRadius:15).addClip()
    cg.translateBy(x:frameBox.minX,y:frameBox.minY);cg.scaleBy(x:scale,y:scale)
    cg.translateBy(x:0,y:-0.78*(724-724/zoom))
    v.draw(v.bounds)
    if let frame=takeStart,let take=v.selectedTake,let r=glow(.trimTake) {
        let span=v.cut ?? 0..<take.frames
        let pos=span.lowerBound+((tick-frame)*block)%span.count
        let x=r.minX+r.width*Double(pos)/Double(take.frames)
        box(CGRect(x:x,y:r.minY,width:2,height:r.height),orange)
    }
    if !v.onStage && v.browser==nil && !v.help && v.picker==nil && editor {
        // Briefly expose the whole inspector when a control there changes.
        if sideControl(marker) && zoom>1.12 {cg.restoreGState();return}
    }
    highlight();cg.restoreGState()
}
private func sideControl(_ a:Action?)->Bool {
    guard let a else {return false}
    switch a {
    case .slider,.inspector,.tune,.slices,.reverse,.seed,.pin,.solo,.delay,.cycle,.source,.rule,.chain,.play,.take,.bpm,.section,.preset,.track,.record,.key,.padSelect,.mode,.follow,.keyTarget,.export,.axis,.trim,.mute,.number,.freeze,.wide:return true
    default:return false
    }
}
private func folder(_ index:Int) {
    box(frameBox,NSColor(0x1c2430),16)
    label("Export   /   16 bars",112,188,40,ink,true)
    label("STEREO     48 kHz     00:32",1295,187,24,blue,true,1,true)
    let files=exports.map{$0+".wav"}+["Notes.mid","Sketch.json"]
    let descriptions=["Complete loop","Drum kit","Bass","Chords","Melody","Shared effects and master residual","Performed triggers","Editable arrangement"]
    for i in 0..<files.count {
        let y=286+Double(i)*78
        let active=i==index
        if active {box(CGRect(x:92,y:y-33,width:1229,height:67),NSColor(0x244dc5),11)}
        label(files[i],126,y,31,active ? white:ink,true,0,true)
        label(descriptions[i],537,y,28,active ? white:secondaryInk)
        if let n=sourceMix, (n==0 && i==0) || (n>0 && i>0 && i<=n) {
            dot(CGPoint(x:1260,y:y),9,orange)
            label("ON",1229,y,22,ink,true,1,true)
        }
    }
}
private func pads(_ x:Double) {
    let area=CGRect(x:x,y:637,width:451,height:211)
    for row in 0..<4 {
        let r=area.column(row,of:4,gap:7),active=row==v.selected
        box(r,active ? NSColor(0x273f74):NSColor(0x222b39),12)
        label(padKeys[row],r.midX,r.minY+31,25,active ? white:secondaryInk,true,0.5,true)
        if let g=m.gestures.values.first(where:{$0.lane==row}) {
            let p=CGPoint(x:r.minX+15+g.x*(r.width-30),y:r.maxY-15-g.y*(r.height-72))
            dot(p,20,orange.alpha(0.2));dot(p,10,orange)
        }
    }
    label(v.widePad ? "FULL WIDTH   /   "+padKeys[v.selected]:"TOUCH POSITION",x,888,19,secondaryInk,true,0,true)
}
private func gridView(_ x:Double) {
    for i in 0..<4 {
        let y=652+Double(i)*65,l=m.effective(i),active=v.selected==i
        let pos=l.index(Int(m.position),m.origin),page=pos/16
        let quiet=l.voice.muted || (m.solo != nil && m.solo != i)
        label(padKeys[i],x,y,24,active ? blue:secondaryInk,true,0,true)
        for j in 0..<16 {
            let n=page*16+j, on=l.has(n) && n<l.length
            let colour = on ? (quiet ? NSColor(0x485567):active ? blue:ink) : bar
            let xx=x+45+Double(j)*25.2
            box(CGRect(x:xx,y:y-11,width:20,height:22),colour,4)
            if m.playing && pos==n {box(CGRect(x:xx,y:y+16,width:20,height:4),orange,2)}
        }
    }
    label("SECTION  "+sections[m.section]+"    /    \(m.bpm) BPM",x,889,20,secondaryInk,true,0,true)
}
func drawLesson() throws {
    NSGraphicsContext.saveGraphicsState();defer{NSGraphicsContext.restoreGraphicsState()}
    NSGraphicsContext.current=graphics
    let index=tick/(20*fps),current=lessons[index],side=1416.0
    let local=time-Double(index)*20
    box(CGRect(x:0,y:0,width:1920,height:1080),dark)
    emblem(cg,CGPoint(x:70,y:53),1.25,blue)
    label("Silmarillion",111,52,35,ink,true);label(number(chapter)+"    /    "+heading,367,53,30,secondaryInk,true)
    let timer=String(format:"%d:%02d   /   %d:00",Int(time)/60,Int(time)%60,duration/60)
    label(timer,1871,53,23,secondaryInk,true,1,true)
    if let index=libraryIndex {folder(index)} else {screen()}
    label("STEP  "+number(index+1)+"   /   "+number(lessons.count),side,147,23,blue,true,0,true)
    let title=lines(current[0],48,456,true)
    precondition(title.count<=3)
    for (i,line) in title.enumerated() {label(line,side,239+Double(i)*61+12*(1-smooth(local/0.36)),48,ink,true)}
    let size=min(30,30*401/max(1,measure(current[1],30,true)))
    let w=measure(current[1],size,true)+42
    box(CGRect(x:side,y:419,width:w,height:68),NSColor(0x254eca),12)
    label(current[1],side+21,453,size,white,true)
    box(CGRect(x:side,y:570,width:451,height:2),bar)
    if v.track || v.onStage {pads(side)} else {gridView(side)}
    let sentence=current[local<9.9 ? 2:3]
    var size2=34.0,caption=lines(sentence,34,1718,false)
    while caption.count>2 {size2-=1;caption=lines(sentence,size2,1718,false)}
    let y=caption.count==1 ? 989.0:968.0
    for (i,line) in caption.enumerated(){label(line,960,y+Double(i)*43,size2,ink,false,0.5)}
    box(CGRect(x:48,y:1055,width:1824,height:5),bar,2)
    box(CGRect(x:48,y:1055,width:1824*time/Double(duration),height:5),blue,2)
    if check {return}
    cg.flush()
    let bytes=Data(bytesNoCopy:cg.data!,count:width*height*4,deallocator:.none)
    try FileHandle.standardOutput.write(contentsOf:bytes)
}
