import AppKit

/// Dimensions shared by the editor, performance surface and sound browser.
struct Layout {
    let width:Double
    var inset:Double {width<1040 ? 16:20}
    var inspector:Double {max(268,min(332,round(width*0.259)))}
    var split:Double {width-inspector}
    var compact:Bool {width<1040}
    static let header=64.0
    static let tool=32.0
    static let field=28.0
    static let foot=34.0
}

// Each key hint is laid out as a separate glyph. Native keyboard symbols
// have different side bearings and baselines from the word beside them.
enum KeyHint:Equatable {
    case letter(String), shift, tab, enter
    var width:Double {
        if case .letter(let key)=self {return max(17,ceil(measure(key,10.5,true,true))+8)}
        return 19
    }
    func draw(_ x:Double,_ y:Double,_ color:NSColor,_ backdrop:NSColor) {
        let r=CGRect(x:x,y:y-8.5,width:width,height:17).aligned
        let cx=r.midX,cy=r.midY
        box(r,backdrop,3.5)
        func point(_ x:Double,_ y:Double)->CGPoint {CGPoint(x:cx+x,y:cy+y)}
        switch self {
        case .letter(let key):label(key,cx,cy,10.5,color,true,0.5,true)
        case .shift:
            pen([point(0,-4.3),point(4.6,0.5),point(2,0.5),point(2,4),
                 point(-2,4),point(-2,0.5),point(-4.6,0.5)],color,1.25,closed:true)
        case .tab:
            pen([point(-5,0),point(2,0)],color,1.25)
            pen([point(-0.5,-2.5),point(2,0),point(-0.5,2.5)],color,1.25)
            pen([point(4.5,-3),point(4.5,3)],color,1.25)
        case .enter:
            pen([point(4,-3.5),point(4,1.4),point(-4.2,1.4)],color,1.25)
            pen([point(-1.8,-1.2),point(-4.5,1.4),point(-1.8,4)],color,1.25)
        }
    }
}

extension Surface {
    var layoutMetrics:Layout {Layout(width:bounds.width)}
    func isOver(_ a:Action)->Bool { picker==nil && hover==a }
    func engaged(_ a:Action)->Bool { (pressed?.action==a && picker==nil) || picker?.anchor.action==a }

    func button(_ r:CGRect,_ action:Action,_ name:String,_ active:Bool=false,_ menu:Bool=false,
                key:KeyHint?=nil,small:Bool=false,enabled:Bool=true) {
        let rect=r.aligned
        if enabled {target(rect,action)}
        // A command can appear in two places (the toolbar and a local
        // inspector). Give the pointer state only to the actual control.
        let control=Target(rect:rect,action:action)
        let open=picker?.anchor==control
        let over=isOver(action) && rect.contains(feel.pointer ?? .zero)
        let down=pressed==control || open
        let ink = !enabled ? muted:active ? white:open ? accent:black
        let fill = !enabled ? face:active ? accent:open ? selectedPaper:down ? pressedFace:over ? NSColor(0xf9fafc):white
        let border = !enabled ? grid:active || open ? accent:down || over ? NSColor(0x9b9e98):edge
        let fontSize=small ? 12.0:13.0
        outline(rect,fill,border,rect.height<=25 ? 5:6)
        if menu {
            let tight=rect.width<58
            let centered:Bool
            switch action {
            case .derive,.export,.rowMenu,.duplicate,.putTake,.printTake:centered=true
            default:centered=tight
            }
            let shown=clipped(name,width:rect.width-(tight ? 24:32),size:fontSize,strong:centered)
            if shown != name {clippedControl?(action,name)}
            let space=tight ? 9.0:12.0
            let w=measure(shown,fontSize,centered)
            let x=centered ? rect.midX-(w+space+5)/2:rect.minX+10
            let mark=centered ? x+w+space+1.75:rect.maxX-14
            label(shown,x,rect.midY,fontSize,ink,centered)
            chevron(mark,rect.midY,open ? accent:active ? white:muted,up:open)
            return
        }
        if let key {
            let gap=7.0
            let text=clipped(name,width:rect.width-key.width-gap-12,size:fontSize,strong:true)
            if text != name {clippedControl?(action,name)}
            let nameWidth=measure(text,fontSize,true)
            let x=rect.midX-(nameWidth+gap+key.width)/2
            label(text,x,rect.midY,fontSize,ink,true)
            key.draw(x+nameWidth+gap,rect.midY,active ? white:secondary,active ? white.alpha(0.2):down || !enabled ? grid:face)
        } else if name=="•••" {
            for dx in [-5.0,0,5] {dot(CGPoint(x:rect.midX+dx,y:rect.midY),1.35,ink)}
        } else {
            let text=clipped(name,width:rect.width-10,size:fontSize,strong:true)
            if text != name {clippedControl?(action,name)}
            label(text,rect.midX,rect.midY,fontSize,ink,true,0.5)
        }
    }

    func number(_ r:CGRect,_ a:Action,_ n:Int) {
        let rect=r.aligned
        target(rect,a)
        let focus=engaged(a) || isOver(a)
        let t=stillTime ?? now
        if feel.numbers[a]?.value != n {
            let old=feel.numbers[a]?.value ?? n
            feel.numbers[a]=Feedback.Change(previous:old,value:n,start:t)
            if n != old {feel.until=t+0.15}
        }
        let change=feel.numbers[a]!
        let animate = !feel.reduced && !(pressed?.action==a && moved) && abs(change.previous-n)==1
        let remaining=animate ? pow(1-min(1,max(0,(t-change.start)/0.13)),3):0
        let offset=(n>change.previous ? 1.0:-1.0)*rect.height
        outline(rect,focus ? selectedPaper:white,focus ? accent:edge,6)
        let x=rect.maxX-10,y=rect.midY
        for sign in [-1.0,1.0] {
            let cy=y+sign*3.7
            pen([CGPoint(x:x-2.45,y:cy-sign*1.1),CGPoint(x:x,y:cy+sign*1.1),CGPoint(x:x+2.45,y:cy-sign*1.1)],focus ? accent:muted,1.15)
        }
        let mid=a == .bpm ? rect.minX+21:rect.midX-6
        if a == .bpm {label("bpm",rect.minX+39,rect.midY,12,secondary)}
        NSGraphicsContext.saveGraphicsState()
        rect.insetBy(dx:1,dy:1).clip()
        if remaining>0 {label(String(change.previous),mid,y-offset*(1-remaining),12,muted,false,0.5,true)}
        label(String(n),mid,y+offset*remaining,12,focus ? accent:black,true,0.5,true)
        NSGraphicsContext.restoreGraphicsState()
    }

    func segmented(_ r:CGRect,_ names:[String],_ index:Int,_ action:(Int)->Action) {
        let area=r.aligned
        box(area,NSColor(0xe1e2de),7)
        let inside=area.insetBy(dx:2,dy:2)
        let small=inside.width/Double(names.count)<67
        for (i,name) in names.enumerated() {
            let rect=inside.column(i,of:names.count,gap:0)
            let a=action(i)
            target(rect.insetBy(dx:0,dy:-2),a)
            if i==index {box(rect,white,5)}
            else if isOver(a) {box(rect,white.alpha(0.47),5)}
            label(name,rect.midX,rect.midY,small ? 12:13,i==index ? accent:secondary,i==index,0.5)
        }
    }

    // The rail and handle use a fixed profile. Pointer movement only changes
    // the value, never the height, weight or spacing of surrounding marks.
    func faderTravel(_ hit:CGRect)->CGRect {
        hit.insetBy(dx:3,dy:0)
    }
    func fader(_ hit:CGRect,_ value:Double,_ action:Action,centered:Bool=false,disabled:Bool=false) {
        let travel=faderTravel(hit)
        let left=travel.minX,right=travel.maxX
        let pos=snap(left+min(1,max(0,value))*(right-left))
        let cy=snap(hit.midY)
        let focus = !disabled && (isOver(action) || engaged(action))
        let ink=disabled ? NSColor(0xb7bab4):focus ? accent:black
        let start=centered ? snap(hit.midX):left
        let railY=snap(cy-1.5)
        box(CGRect(x:left,y:railY,width:right-left,height:3),disabled ? grid:inactiveTrack,1.5)
        if abs(start-pos)>0 {
            box(CGRect(x:min(start,pos),y:railY,width:abs(start-pos),height:3),ink,1.5)
        }
        let handle=CGRect(x:snap(pos-2.5),y:snap(cy-6.5),width:5,height:13)
        box(handle,ink,1.75)
    }
    func sliderValue(_ i:Int)->Double {
        let lane=m.effective(selected)
        return [lane.tone,lane.voice.tail,lane.voice.gain,m.scatter,m.room,m.volume,
               (lane.patch.pan+1)/2,lane.patch.colour,m.groove.swing,m.groove.quantize,
               m.groove.echo,m.groove.feedback/0.85][i]
    }
    func slider(_ i:Int,_ x:Double,_ y:Double,_ w:Double) {
        let lane=m.effective(selected)
        let v=sliderValue(i)
        let a=Action.slider(i)
        let start=x+72.0
        let rect=CGRect(x:start,y:y-13,width:max(50,w-108),height:26).aligned
        target(rect,a)
        let title=i==7 && lane.patch.kit==nil ? lane.instrument(selected).colourName:settings[i]
        label(title,x,rect.midY,13,secondary)
        fader(rect,v,a,centered:i==6)
        let raw=i==6 ? lane.patch.pan:i==11 ? m.groove.feedback:v
        let number=Int((raw*100).rounded())
        let readout=i==6 && number==0 ? "C":String(number)
        label(readout,x+w,rect.midY,12,isOver(a) || engaged(a) ? accent:black,false,1,true)
    }
    func faderValue(_ x:Double,in rect:CGRect)->Double {
        if let fineStart {return max(0,min(1,fineStart+(x-downPoint.x)/550))}
        let travel=faderTravel(rect)
        return max(0,min(1,(x-travel.minX)/max(1,travel.width)))
    }
}

extension Surface {
    func shortcutLegend(_ items:[(KeyHint,String)],_ start:Double,_ y:Double) {
        var x=start
        for (key,word) in items {
            key.draw(x,y,secondary,pressedFace)
            x+=key.width+6
            label(word,x,y,12,muted)
            x+=ceil(measure(word,12))+16
        }
    }
}

extension Surface {
    override func resetCursorRects() {
        super.resetCursorRects()
        for region in cursorLayout {
            let cursor:NSCursor
            switch region.action {
            case .slider,.design,.phraseDial,.trim,.sustain:cursor = .resizeLeftRight
            case .bpm,.seed,.degreeShift,.tune,.number,.kitTrim,.delay:cursor = .resizeUpDown
            case .pad,.pitch,.shape,.motionPoint:cursor = .crosshair
            case .select,.takeAudio,.takeMIDI:cursor = .openHand
            default:continue
            }
            addCursorRect(region.rect,cursor:cursor)
        }
    }
}
