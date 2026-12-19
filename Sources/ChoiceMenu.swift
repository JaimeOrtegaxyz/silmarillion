import AppKit

// A menu is drawn in the instrument's own coordinate space. The transport
// keeps running, and a change of screen or window size cannot leave an
// orphan panel behind. Its rows keep the command indices of the source.
struct ChoiceMenu {
    let anchor:Target
    let names:[String]
    let selected:Set<Int>
    let separators:Set<Int>
    let heading:(String,String)?
    let frame:CGRect
    let rowHeight:Double
    let capacity:Int
    var first=0
    var highlighted:Int?
    var thumbGrab:Double?
    var scrollRemainder=0.0
    var search="", searchTime=0.0
    var scrolls:Bool {capacity<names.count}
    var scrollRail:CGRect {
        CGRect(x:frame.maxX-12,y:listStart,width:12,height:frame.maxY-Self.inset-listStart)
    }
    var scrollThumb:CGRect {
        let track=scrollRail
        let h=max(18,Double(capacity)*track.height/Double(names.count))
        let y=track.minY+Double(first)/Double(max(1,names.count-capacity))*(track.height-h)
        return CGRect(x:track.midX-1.5,y:y,width:3,height:h)
    }
    static let gap=5.0
    static let inset=5.0
    static let separator=9.0
    static let headingHeight=33.0
    private var headerHeight:Double {heading==nil ? 0:Self.headingHeight}
    var listStart:Double {frame.minY+Self.inset+headerHeight}
    var visible:Range<Int> {first..<min(first+capacity,names.count)}

    init(_ t:Target,_ choices:[String],_ current:Int,_ bounds:CGRect,_ section:Int,_ lane:Lane,_ solo:Bool) {
        anchor=t;names=choices
        selected=t.action == .rowMenu ? Set([lane.voice.muted ? 7:-1,solo ? 8:-1,lane.patch.pinned ? 9:-1].filter{$0>=0}):
            current>=0 ? [current]:[]
        switch t.action {
        case .preset:separators=[6,7,16]
        case .rowMenu:separators=[2,4,7]
        case .slices:separators=[5,8]
        case .export:separators=[2,7]
        case .duration,.source,.routeMode:separators=[1]
        case .takeLength,.cycle:separators=[5]
        case .order:separators=[4]
        default:separators=[]
        }
        heading=t.action == .derive ? (sections[section],sections[(section+1)%4]):nil
        let margin=10.0
        let r=t.rect
        let above=r.minY-bounds.minY-margin-Self.gap
        let below=bounds.maxY-r.maxY-margin-Self.gap
        let title=heading==nil ? 0:Self.headingHeight
        let sep=Double(separators.filter{$0<choices.count}.count)*Self.separator
        let extra=Self.inset*2+title+sep
        let row=choices.count>=12 ? 28.0:30.0
        rowHeight=row
        let count=min(choices.count,max(1,Int(floor((max(above,below)-extra)/row))))
        capacity=count
        let h=extra+row*Double(count)
        let desired=ceil((choices.map{measure($0,13,true)}.max() ?? 0)+56)
        let minWidth:Double
        switch t.action {
        case .key,.laneMenu,.duration,.blendTarget,.degreeShift,.order:minWidth=116
        case .derive:minWidth=188
        case .preset:minWidth=220
        default:minWidth=158
        }
        let w=min(bounds.width-margin*2,max(minWidth,r.width,min(380,desired)))
        let opensBelow=below>=h || below>=above
        let alignRight:Bool
        switch t.action {
        case .derive,.export,.scale,.takeLength,.slices,.putTake,.duplicate,.blendTarget:alignRight=true
        default:alignRight=r.minX+w>bounds.maxX-margin
        }
        let x=alignRight ? r.maxX-w:r.minX
        let y=opensBelow ? r.maxY+Self.gap:r.minY-Self.gap-h
        frame=CGRect(x:max(margin,min(x,bounds.maxX-w-margin)),y:y,width:w,height:h).aligned
        if count<choices.count && current>=count {first=min(choices.count-count,max(0,current-count/2))}
    }
    func row(_ i:Int)->CGRect {
        let lines=separators.filter { $0>first && $0<=i }.count
        let y=listStart+Double(i-first)*rowHeight+Double(lines)*Self.separator
        let gutter=scrolls ? 6.0:0.0
        let width=Double(frame.width)-2*Self.inset-gutter
        return CGRect(x:Double(frame.minX)+Self.inset,y:y,width:width,height:rowHeight).aligned
    }
    func index(at p:CGPoint)->Int? {visible.first { row($0).contains(p) }}
    mutating func focus(_ i:Int) {
        highlighted=i
        first=min(max(0,names.count-capacity),max(0,min(i,max(first,i-capacity+1))))
    }
    mutating func scroll(_ delta:Int) {
        first=max(0,min(names.count-capacity,first+delta))
    }
    func draw() {
        NSGraphicsContext.saveGraphicsState()
        let shadow=NSShadow()
        shadow.shadowOffset=NSSize(width:0,height:-4)
        shadow.shadowBlurRadius=14
        shadow.shadowColor=black.alpha(0.15)
        shadow.set()
        box(frame,white,9)
        NSGraphicsContext.restoreGraphicsState()
        outline(frame,white,NSColor(0xc6c9c3),9)
        if let (a,b)=heading {
            let y=frame.minY+18
            label("Section",frame.minX+15,y,12,muted)
            label(a,frame.maxX-61,y,12,black,true,0.5,true)
            let x=frame.maxX-42
            pen([CGPoint(x:x-5,y:y),CGPoint(x:x+5,y:y)],muted,1.25)
            pen([CGPoint(x:x+2,y:y-3),CGPoint(x:x+5,y:y),CGPoint(x:x+2,y:y+3)],muted,1.25)
            label(b,frame.maxX-22,y,12,accent,true,0.5,true)
            box(CGRect(x:frame.minX+14,y:listStart-4,width:frame.width-28,height:1),grid)
        }
        for i in visible {
            let r=row(i),highlight=highlighted==i,current=selected.contains(i)
            if separators.contains(i) && i != first {
                box(CGRect(x:r.minX+8,y:r.minY-5,width:r.width-16,height:1),grid)
            }
            if highlight {box(r,wash,5)}
            let ink=current || highlight ? accent:black
            let text=clipped(names[i],width:r.width-40,size:13,strong:current)
            label(text,r.minX+10,r.midY,13,ink,current)
            if current {tickMark(r.maxX-14,r.midY,accent)}
        }
        if scrolls {box(scrollThumb,thumbGrab==nil ? edge:muted,1.5)}
    }
}

extension Surface {
    func popup(_ t:Target,_ choices:[String],_ current:Int = -1) {
        guard !choices.isEmpty else {return}
        menuSection=m.section
        picker=ChoiceMenu(t,choices,current,bounds,menuSection,m.lanes[selected],m.solo==selected)
        pressed=nil;hover=nil;needsDisplay=true
    }
    func dismissMenu() {
        guard picker != nil else {return}
        picker=nil;pressed=nil;hover=nil;needsDisplay=true
    }
    func pickItem(_ n:Int) {
        guard let menu=picker,menu.names.indices.contains(n) else {return}
        dismissMenu()
        choose(menu.anchor.action,n)
    }
    func moveInMenu(_ p:CGPoint) {
        guard let menu=picker else {return}
        let index=menu.index(at:p)
        if index != menu.highlighted {picker?.highlighted=index;needsDisplay=true}
    }
    func dragInMenu(_ p:CGPoint) {
        guard let menu=picker,let offset=menu.thumbGrab else {moveInMenu(p);return}
        let dy=max(1,menu.scrollRail.height-menu.scrollThumb.height)
        let fraction=min(1,max(0,(p.y-menu.listStart-offset)/dy))
        picker?.first=Int((Double(menu.names.count-menu.capacity)*fraction).rounded())
        picker?.highlighted=nil;needsDisplay=true
    }
    func menuDown(_ p:CGPoint,option:Bool)->Bool {
        guard let menu=picker else {return false}
        if menu.frame.contains(p) {
            if menu.scrolls && menu.scrollRail.contains(p) {
                let thumb=menu.scrollThumb
                picker?.thumbGrab=thumb.insetBy(dx:-5,dy:0).contains(p) ? p.y-thumb.minY:thumb.height/2
                dragInMenu(p)
            } else {moveInMenu(p)}
            return true
        }
        dismissMenu()
        if let t=find(p),t != menu.anchor {
            menuAll=option
            switch t.action {
            case .preset,.derive,.key,.scale,.laneMenu,.field,.rowMenu,.contour,.rule,.source,.axis,
                 .cycle,.slices,.duration,.order,.duplicate,.takeLength,.browseTakes,.printTake,.putTake,
                 .export,.blendTarget,.style,.engine,.interval,.material,.routeMode,.routeInput:
                _=designMenu(t) || self.menu(for:t)
            default:break
            }
        }
        return true
    }
    func menuUp(_ p:CGPoint) {
        guard let menu=picker else {return}
        if menu.thumbGrab != nil {picker?.thumbGrab=nil;moveInMenu(p);needsDisplay=true;return}
        if let i=menu.index(at:p) {pickItem(i);return}
        if !menu.frame.contains(p) && !menu.anchor.rect.contains(p) {dismissMenu();return}
    }
    override func scrollWheel(with e:NSEvent) {
        guard var menu=picker else {super.scrollWheel(with:e);return}
        let point=convert(e.locationInWindow,from:nil)
        guard menu.scrolls && menu.frame.contains(point) else {return}
        let dy=e.scrollingDeltaY
        if e.hasPreciseScrollingDeltas {
            menu.scrollRemainder-=dy
            let steps=Int(menu.scrollRemainder/menu.rowHeight)
            menu.scroll(steps)
            menu.scrollRemainder-=Double(steps)*menu.rowHeight
        } else if dy != 0 {menu.scroll(dy>0 ? -1:1)}
        menu.highlighted=menu.index(at:point)
        picker=menu;needsDisplay=true
    }
    func menuKey(_ e:NSEvent)->Bool {
        guard var menu=picker else {return false}
        let n=menu.names.count
        let current=menu.highlighted ?? menu.selected.min()
        switch e.keyCode {
        case 53,48:dismissMenu();return true
        case 36,76,49:
            if let i=current {pickItem(i)} else {menu.focus(0);picker=menu;needsDisplay=true}
            return true
        case 125:menu.focus(((current ?? -1)+1)%n)
        case 126:menu.focus(((current ?? 0)+n-1)%n)
        case 115:menu.focus(0)
        case 119:menu.focus(n-1)
        case 116:menu.focus(max(0,(current ?? 0)-menu.capacity))
        case 121:menu.focus(min(n-1,(current ?? 0)+menu.capacity))
        default:
            guard let s=e.charactersIgnoringModifiers,!s.isEmpty else {return true}
            if now-menu.searchTime>0.72 {menu.search=""}
            menu.searchTime=now
            menu.search+=s.lowercased()
            let match:(String)->Int?={ prefix in
                menu.names.firstIndex { $0.lowercased().hasPrefix(prefix) }
            }
            if let i=match(menu.search) {menu.focus(i)}
            else if let i=match(s.lowercased()) {menu.search=s.lowercased();menu.focus(i)}
        }
        picker=menu;needsDisplay=true
        return true
    }
}
