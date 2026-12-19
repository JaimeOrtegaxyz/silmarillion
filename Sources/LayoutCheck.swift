import AppKit

// Exercise the real hit rectangles, not a separate mock-up. Rendering to a
// bitmap keeps these tests off the user's keyboard and desktop.
func checkLayouts() throws {
    let s=Surface(frame:CGRect(x:0,y:0,width:1180,height:724))
    let m=s.m
    m.load(Pieces.first)
    s.stillTime=0;s.rowKeys=true
    let folder=URL(fileURLWithPath:"build/Layouts")
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    var issues=Set<String>(),checks=0
    s.clippedControl={action,title in
        issues.insert("Truncated \(action)   \(title)")
    }
    func locate(_ a:Action)->Target {
        guard let t=s.targets.first(where:{$0.action==a}) else {preconditionFailure("Missing \(a)")}
        return t
    }
    func open(_ a:Action) {
        let t=locate(a)
        precondition(s.designMenu(t) || s.menu(for:t))
        guard let picker=s.picker else {preconditionFailure("No menu for \(a)")}
        precondition(s.bounds.contains(picker.frame) && !picker.frame.intersects(t.rect))
        for n in picker.visible {
            let row=picker.row(n)
            precondition(picker.frame.contains(row) && picker.index(at:CGPoint(x:row.midX,y:row.midY))==n)
        }
    }
    func frame(_ w:Int,_ h:Int,_ name:String?=nil,_ scale:Int=1,_ crop:CGRect?=nil) throws {
        try autoreleasepool {
            s.setFrameSize(NSSize(width:w,height:h))
            let area=crop ?? s.bounds
            let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(area.width)*scale,pixelsHigh:Int(area.height)*scale,
                bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            NSGraphicsContext.saveGraphicsState()
            let context=NSGraphicsContext(bitmapImageRep:bitmap)!
            let cg=context.cgContext
            cg.translateBy(x:0,y:area.height*Double(scale))
            cg.scaleBy(x:Double(scale),y:Double(-scale))
            cg.translateBy(x:-area.minX,y:-area.minY)
            NSGraphicsContext.current=NSGraphicsContext(cgContext:cg,flipped:true)
            s.draw(s.bounds)
            NSGraphicsContext.restoreGraphicsState()
            if let name {
                let data=bitmap.representation(using:.png,properties:[:])!
                try data.write(to:folder.appendingPathComponent(name+".png"))
            }
            for t in s.targets {
                let center=CGPoint(x:t.rect.midX,y:t.rect.midY)
                if !s.bounds.contains(t.rect) || s.find(center)?.action != t.action {
                    issues.insert("Hidden \(t.action), \(w) x \(h) in \(s.editor)")
                }
            }
            if s.picker==nil && s.browser==nil && !s.help {
                let header=s.targets.filter {$0.rect.minY<Layout.header}
                for t in header where abs(t.rect.midY-Layout.header/2)>0.01 || t.rect.height != Layout.tool {
                    issues.insert("Header misalignment \(t.action)")
                }
                for (j,t) in header.enumerated() {
                    for u in header.dropFirst(j+1) where t.rect.intersection(u.rect).width>0.5 {
                        issues.insert("Header collision \(t.action) with \(u.action)")
                    }
                }
                if !s.onStage {
                    let side=s.targets.filter {t in
                        t.rect.minX>s.layoutMetrics.split && t.rect.minY>=Layout.header && t.rect.maxY<=s.bounds.height-Layout.foot
                    }
                    for (j,a) in side.enumerated() {
                        for b in side.dropFirst(j+1) {
                            let overlap=a.rect.intersection(b.rect)
                            if overlap.height>0.5 && overlap.width>0.5 {
                                issues.insert("Inspector collision \(a.action), \(b.action) at \(w)×\(h)")
                            }
                        }
                    }
                    let y=locate(.tab(.steps)).rect.midY
                    let controls=s.targets.filter {abs($0.rect.midY-y)<4}
                    for (j,t) in controls.enumerated() {
                        if abs(t.rect.midY-y)>0.51 {issues.insert("Not centered \(t.action)")}
                        for u in controls.dropFirst(j+1) where t.rect.intersection(u.rect).width>0.5 {
                            issues.insert("Editor collision \(t.action) with \(u.action) at \(w)")
                        }
                    }
                }
            }
            checks+=1
        }
    }

    for (width,height) in [(920,622),(948,650),(1000,700),(1039,699),(1040,700),(1050,660),
                           (1090,668),(1100,680),(1160,700),(1180,724),(1200,756),(1280,752),
                           (1380,836),(1440,900),(1680,992)] {
        for tab in Editor.allCases {
            s.editor=tab
            s.selected=tab == .steps ? 0:1
            s.inspectorTab=tab.rawValue%3
            try frame(width,height,width==1680 ? "large-"+tab.name:nil)
        }
        s.editor = .steps;s.inspectorTab=0
        s.selected=1
        let saved=m.groove.padModes
        m.groove.padModes[1]=0
        for i in 0..<3 {s.inspectorTab=i;try frame(width,height,width==1040 ? "wide-short-\(i)":nil)}
        m.groove.padModes=saved;s.inspectorTab=0
        s.onStage=true;try frame(width,height);s.onStage=false
        s.selected=0
        s.openBrowser(0);try frame(width,height);s.closeBrowser(false)
        s.openBrowser(0,phrases:true);try frame(width,height);s.closeBrowser(false)
        var l=[Float](repeating:0,count:64),r=l
        synthRender(m.sound.core,&l,&r,64)
    }
    s.editor = .steps;s.inspectorTab=0;s.selected=0
    try frame(1180,724,"instrument",2)
    try frame(1180,724,"inspector",2,CGRect(x:874,y:64,width:306,height:626))
    try frame(1180,724,"transport",2,CGRect(x:0,y:0,width:1180,height:64))
    try frame(1180,724,"repeat",2,CGRect(x:1048,y:77,width:117,height:39))
    try frame(1180,724,"slider",2,CGRect(x:955,y:325,width:188,height:44))
    open(.derive)
    try frame(1180,724,"derive",2,CGRect(x:625,y:0,width:315,height:369))
    let menu=s.picker!
    let first=menu.row(0)
    s.moveInMenu(CGPoint(x:first.midX,y:first.midY))
    try frame(1180,724,"menu-hover",2,CGRect(x:631,y:0,width:300,height:352))
    s.dismissMenu()
    for a in [Action.preset,.key,.scale,.rowMenu,.export] {
        open(a)
        try frame(1180,724,"open-"+String(describing:a))
        s.dismissMenu()
    }
    for (i,v) in [0.0,0.5,1.0].enumerated() {
        m.edit(0){ $0.tone=v }
        s.hover = .slider(0)
        try frame(1180,724,"fader-\(i)",2,CGRect(x:880,y:325,width:300,height:44))
    }
    s.hover=nil
    s.editor = .design;s.selected=1
    try frame(920,622,"design-min",2)
    s.editor = .shape;s.parameter = .condition
    try frame(920,622)
    s.editor = .steps
    m.groove.padModes=[1:0];try frame(920,622,"rhythm-min")
    s.onStage=true;try frame(920,622,"perform-min");s.onStage=false
    s.help=true
    for i in 0..<6 {s.helpPage=i;try frame(920,622,"help-\(i)")}
    s.help=false
    // The menu stays in the same view as the running patch. Check the input
    // handlers as well as the drawing so its rectangle is never decorative.
    s.selected=0;s.editor = .steps;s.inspectorTab=0
    try frame(1180,724)
    func center(_ r:CGRect)->CGPoint {CGPoint(x:r.midX,y:r.midY)}
    func mouse(_ kind:NSEvent.EventType,_ point:CGPoint,_ flags:NSEvent.ModifierFlags=[]) {
        let event=NSEvent.mouseEvent(with:kind,location:s.convert(point,to:nil),modifierFlags:flags,timestamp:0,
                                     windowNumber:0,context:nil,eventNumber:1,clickCount:1,pressure:1)!
        switch kind {
        case .leftMouseDown:s.mouseDown(with:event)
        case .leftMouseDragged:s.mouseDragged(with:event)
        case .mouseMoved:s.mouseMoved(with:event)
        default:s.mouseUp(with:event)
        }
    }
    func click(_ action:Action) {
        let p=center(locate(action).rect)
        mouse(.leftMouseDown,p);mouse(.leftMouseUp,p)
    }
    func press(_ key:UInt16,_ text:String="") {
        let event=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,
                                    windowNumber:0,context:nil,characters:text,charactersIgnoringModifiers:text,
                                    isARepeat:false,keyCode:key)!
        s.keyDown(with:event)
    }
    // Check the physical boundaries, independently of playSpan. A click
    // or drag a half point across a printed kit divider must play its neighbour.
    m.groove.padModes[0]=1
    for (w,h) in [(920,622),(1180,724),(1680,992)] {
        try frame(w,h)
        let pad=locate(.pad(0)).rect,strip=pad.insetBy(dx:12,dy:0)
        for i in 1...7 {
            let boundary=strip.minX+strip.width*Double(i)/8
            let left=CGPoint(x:boundary-0.5,y:strip.midY),right=CGPoint(x:boundary+0.5,y:strip.midY)
            mouse(.leftMouseDown,left)
            precondition(m.gestures["mouse"]?.lastNote==i-1)
            mouse(.leftMouseDragged,right)
            precondition(m.gestures["mouse"]?.lastNote==i)
            mouse(.leftMouseUp,right)
        }
    }
    try frame(1180,724)
    func fineDrag(_ a:Action,read:()->Double) {
        let rect=locate(a).rect
        let start=CGPoint(x:rect.minX+7,y:rect.midY),finish=CGPoint(x:start.x+11,y:start.y)
        let before=read()
        mouse(.leftMouseDown,start,[.option])
        precondition(read()==before)
        mouse(.leftMouseDragged,finish,[.option])
        mouse(.leftMouseUp,finish,[.option])
        precondition(abs(read()-before-0.02)<1e-7 && s.fineStart==nil)
        mouse(.leftMouseDown,CGPoint(x:rect.minX+1,y:rect.midY))
        mouse(.leftMouseUp,CGPoint(x:rect.minX+1,y:rect.midY))
        precondition(read()==0)
        mouse(.leftMouseDown,CGPoint(x:rect.maxX-1,y:rect.midY))
        mouse(.leftMouseUp,CGPoint(x:rect.maxX-1,y:rect.midY))
        precondition(read()==1)
    }
    fineDrag(.slider(4)) {m.room}
    s.inspectorTab=1;s.selected=1;s.editor = .design
    m.edit(1){$0.patch.pan=0}
    try frame(920,622)
    fineDrag(.slider(6)) {s.sliderValue(6)}
    fineDrag(.design(Dial.drift.rawValue)) {m.lanes[1].design.drift}
    s.inspectorTab=0;s.selected=0;s.editor = .steps
    try frame(1180,724)
    print("Mouse hit tests passed at all kit dividers. Verified fine drags and both fader endpoints.")
    let original=m.bank
    s.openBrowser(0)
    try frame(920,622,"browser-kit")
    for i in 0..<8 {
        let hit=s.targets.last(where:{$0.action == .note(i)})!
        let p=center(hit.rect)
        precondition(p.x>s.layoutMetrics.split)
        mouse(.mouseMoved,p);mouse(.leftMouseDown,p)
        precondition(s.mouseKey==i)
        mouse(.leftMouseUp,p)
        precondition(s.mouseKey==nil && m.bank==original)
    }
    s.closeBrowser(false)
    s.openBrowser(0,phrases:true);s.trySound(0)
    try frame(920,622)
    fineDrag(.phraseDial(0)) { (s.browser!.density+1)/2 }
    fineDrag(.phraseDial(1)) { s.browser!.turn }
    s.closeBrowser(false)
    precondition(m.bank==original)
    s.inspectorTab=1;try frame(1180,724)
    let buttons=s.targets.filter {$0.action == .rowMenu}
    precondition(buttons.count==2)
    for (i,target) in buttons.enumerated() {
        let p=center(target.rect)
        mouse(.leftMouseDown,p);mouse(.leftMouseUp,p)
        precondition(s.picker?.anchor==target)
        try frame(1180,724,"row-menu-\(i)")
    }
    s.dismissMenu()
    s.inspectorTab=0
    try frame(1180,724)
    print("Audio browser kit strips, phrase control drags and distinct menu anchors passed.")
    let start=m.bank
    click(.derive)
    precondition(s.picker != nil && s.picker?.heading?.1=="B")
    press(125);press(125)
    precondition(s.picker?.highlighted==1)
    press(53);precondition(s.picker==nil && m.bank==start)
    click(.scale);press(0,"C");press(0,"h")
    precondition(s.picker?.highlighted==8)
    press(36);precondition(m.scale==8 && s.picker==nil)
    let scaleTrigger=center(locate(.scale).rect)
    mouse(.leftMouseDown,scaleTrigger)
    let major=center(s.picker!.row(5))
    mouse(.leftMouseDragged,major)
    precondition(s.picker?.highlighted==5)
    mouse(.leftMouseUp,major);precondition(s.picker==nil && m.scale==5)
    click(.key);click(.derive)
    precondition(s.picker?.anchor.action == .derive)
    let record=center(locate(.record).rect)
    mouse(.leftMouseDown,record);mouse(.leftMouseUp,record)
    precondition(!m.recording && s.picker==nil)
    click(.rowMenu)
    let pin=center(s.picker!.row(9))
    mouse(.leftMouseDown,pin);mouse(.leftMouseUp,pin)
    precondition(m.lanes[0].patch.pinned != start[0][0].patch.pinned)
    click(.rowMenu);click(.rowMenu);precondition(s.picker==nil)
    let fileList=(0..<80).map {"December / take "+String($0+1)}
    s.popup(locate(.rowMenu),fileList,51)
    precondition(s.picker!.visible.contains(51) && s.picker!.scrolls)
    press(119);precondition(s.picker!.visible.contains(79))
    press(115);precondition(s.picker!.first==0)
    let thumb=s.picker!.scrollThumb,rail=s.picker!.scrollRail
    mouse(.leftMouseDown,center(thumb))
    let endPoint=CGPoint(x:rail.midX,y:rail.maxY-1)
    mouse(.leftMouseDragged,endPoint);mouse(.leftMouseUp,endPoint)
    precondition(s.picker!.visible.contains(79))
    s.setFrameSize(NSSize(width:920,height:622));precondition(s.picker==nil)
    print("Menu pointer, drag selection, type-ahead, keyboard, dismissal, scrolling and live resize passed.")
    print("Checked",checks,"native layouts and hit targets.")
    for issue in issues.sorted() {print(issue)}
    if !issues.isEmpty {throw MusicError.message("Found \(issues.count) interface regressions.")}
}
