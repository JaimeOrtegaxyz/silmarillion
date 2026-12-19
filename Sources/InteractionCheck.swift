import AppKit

/// Verify real hit targets and command dispatch on an unpresented view.
/// These events are local inputs to handlers, never sent to the OS.
func interactionCheck(_ view:Surface,draw:(_ name:String)throws->Void) throws {
    let m=view.m
    func menu(_ a:Action,_ tag:Int) {
        let item=NSMenuItem()
        item.representedObject=a;item.tag=tag
        view.choose(item)
    }
    func location(_ a:Action,_ value:Double=0.5)->CGPoint {
        let rect=view.targets.first { $0.action==a }!.rect
        return CGPoint(x:rect.midX,y:rect.maxY-value*rect.height)
    }
    func mouse(_ type:NSEvent.EventType,_ p:CGPoint,flags:NSEvent.ModifierFlags=[]) {
        let event=NSEvent.mouseEvent(with:type,location:view.convert(p,to:nil),modifierFlags:flags,
            timestamp:0,windowNumber:0,context:nil,eventNumber:1,clickCount:1,pressure:1)!
        switch type {
        case .leftMouseDown:view.mouseDown(with:event)
        case .leftMouseDragged:view.mouseDragged(with:event)
        default:view.mouseUp(with:event)
        }
    }
    func click(_ a:Action,_ value:Double=0.5) {
        let p=location(a,value)
        mouse(.leftMouseDown,p);mouse(.leftMouseUp,p)
    }
    func drag(_ from:CGPoint,_ to:CGPoint) {
        mouse(.leftMouseDown,from)
        mouse(.leftMouseDragged,to)
        mouse(.leftMouseUp,to)
    }
    var l=[Float](repeating:0,count:256),r=l
    func tick() {
        synthRender(m.sound.core,&l,&r,256)
        m.update(view.now)
    }
    tick()
    view.resetInput()
    view.editor = .steps
    m.load(3);m.setChain(false)
    view.page=0;view.selected=0
    try draw("empty")
    click(.page(3));try draw("page4")
    click(.step(1,63))
    precondition(m.lanes[1].has(63) && m.lanes[1].length==64 && view.selected==1)
    click(.page(0));try draw("long")
    drag(location(.step(1,3)),location(.step(1,7)))
    precondition(m.lanes[1].count==6)
    drag(location(.select(1)),location(.select(2)))
    precondition(view.isLinked(1,2))
    view.select(1)
    click(.tab(.notes));try draw("edit")
    drag(location(.pitch(6),0.3),location(.pitch(9),0.83))
    precondition(m.lanes[1].cells[6].note==2 && m.lanes[1].cells[9].note==6)
    tick()
    view.parameter = .tone
    click(.tab(.shape));try draw("locks")
    let row=m.lanes[1]
    drag(location(.shape(0),0.05),location(.shape(12),0.98))
    precondition(m.lanes[1].bits==row.bits)
    precondition(m.lanes[1].cells[5].tone!<m.lanes[1].cells[8].tone!)
    view.revertEdit()
    precondition(m.lanes[1]==row)
    menu(.axis(0),Axis.pan.rawValue)
    precondition(m.mapping(1)==[.pan,.density] && m.mapping(2)==[.tone,.density])
    try draw("custom-pad")
    click(.tab(.form));try draw("order")
    click(.addPart(1));click(.degreeShift(2),0.8)
    precondition(m.groove.order.last==1 && m.groove.order.count==5 && m.degreeShift(2)==1)
    tick()
    let pattern=Pattern(m)
    view.openExample()
    precondition(m.name=="Copper" && m.clips[1] != nil && m.totalBars==12)
    view.select(1);view.inspectorTab=0
    try draw("copper")
    menu(.slices,7)
    precondition(m.lanes[1].length==64 && m.lanes[1].patch.fitBars==4)
    for i in 0..<16 { precondition(m.lanes[1].cells[i*4].note==i) }
    menu(.slices,8)
    precondition(Set(m.lanes[1].cells.compactMap(\.note)).count==16)
    tick()
    view.editor = .takes
    try draw("review")
    let wave=view.targets.first { $0.action == .trimTake }!.rect
    drag(CGPoint(x:wave.maxX,y:wave.midY),CGPoint(x:wave.midX,y:wave.midY))
    precondition(view.cut != nil && view.cut!.count<view.selectedTake!.frames)
    menu(.printTake,3)
    precondition(m.bank[3].contains(where: { $0.count>0 }) && m.section==3)
    tick()
    try pattern.restore(m)
    tick()
    precondition(synthDrops(m.sound.core)==0)
    print("Mouse painting, drag routing, Shape rests, section controls, embedded example, slicing and take trim passed.")
    if m.playing {m.play()}
    m.load(Pieces.first);tick()
    view.editor = .steps;view.page=0;view.selected=0;view.inspectorTab=0;view.rowKeys=true
    view.hover=nil;view.noticeUntil=0;view.selectedTake=nil
    try draw("ready")
    let original=m.bank
    click(.instrument(0));try draw("browser-kits")
    click(.bankGroup(0));try draw("browser-drums")
    click(.bankEntry(7));tick()
    precondition(m.name(0)=="Tarmac" && m.bank==original && m.trial != nil)
    try draw("try-drum")
    click(.bankCompare);tick();precondition(m.effective(0)==original[0][0])
    click(.bankCancel);precondition(m.bank==original && view.browser==nil)
    try draw("back-to-score")
    click(.tab(.design));try draw("slots")
    click(.slot(1));try draw("slot-choices")
    click(.bankEntry(7));tick();try draw("slot-voice")
    click(.bankUse);tick()
    precondition(m.lanes[0].patch.kit?.slots[1].name=="Tarmac" && m.lanes[0].cells==original[0][0].cells)
    view.revertEdit();tick()
    precondition(m.bank==original)
    try draw("restored-kit")
    click(.tab(.notes));try draw("kit-grid")
    click(.pitch(0),0.32);tick()
    precondition(m.lanes[0].cells[0].degrees==[0,2])
    view.revertEdit();tick()
    view.select(2);try draw("voice-grid")
    let chord=location(.pitch(0),0.07)
    mouse(.leftMouseDown,chord);mouse(.leftMouseUp,chord)
    let third=location(.pitch(0),0.31)
    mouse(.leftMouseDown,third,flags:.command);mouse(.leftMouseUp,third,flags:.command)
    precondition(m.lanes[2].cells[0].degrees==[0,2])
    try draw("stacked")
    drag(location(.sustain(0)),location(.pitch(4)))
    precondition(m.lanes[2].cells[0].gate==4.5)
    tick();try draw("long-chord")
    click(.tab(.motion));try draw("curve")
    click(.curve(1));try draw("curve-mode")
    drag(location(.motionPoint(2),0.12),location(.motionPoint(8),0.91))
    tick()
    precondition(m.lanes[2].curve(.colour)[8]>0.78 && m.lanes[2].curve(.colour)[2] < -0.6)
    let had=m.lanes[2]
    click(.resetCurve);precondition(m.lanes[2].motion?[1]==nil)
    view.revertEdit();tick()
    precondition(m.lanes[2]==had)
    click(.tab(.steps));try draw("before-lines")
    let memory=m.bank
    click(.phrases);try draw("line-choices")
    click(.bankEntry(1));tick();try draw("line-playing")
    precondition(m.trial != nil && m.bank==memory && m.playing)
    let dial=view.targets.first { $0.action == .phraseDial(0) }!.rect
    let base=m.effective(2)
    drag(CGPoint(x:dial.midX,y:dial.midY),CGPoint(x:dial.maxX-2,y:dial.midY))
    precondition(m.effective(2).count>base.count)
    click(.phraseDial(0));precondition(m.effective(2)==base)
    tick()
    click(.bankCancel);tick()
    precondition(!m.playing && m.trial==nil && m.bank==memory)
    try draw("after-lines")
    click(.phrases);try draw("line-apply")
    click(.bankEntry(1));tick();try draw("line-keep")
    click(.bankScope(1));click(.bankUse);tick()
    precondition(m.trial==nil && m.bank[2][2].bits==base.bits && m.bank[3][2].patch==memory[3][2].patch)
    if m.playing {m.play()}
    view.revertEdit();tick()
    precondition(m.bank==memory)
    view.select(1);view.changeEditor(.design);try draw("dial-check")
    for id in [0,1,2,3,4,5,6,7,8,9,10,11] {
        let rect=view.targets.first(where:{$0.action == .design(id)})!.rect
        drag(CGPoint(x:rect.maxX-1,y:rect.midY),CGPoint(x:rect.minX,y:rect.midY))
        precondition(Dial.allCases[id].position(m.lanes[1])==0)
        drag(CGPoint(x:rect.minX+1,y:rect.midY),CGPoint(x:rect.maxX,y:rect.midY))
        precondition(Dial.allCases[id].position(m.lanes[1])==1)
        tick()
    }
    view.blankScore();tick()
    precondition(m.bank.flatMap{$0}.allSatisfy{$0.count==0 && $0.length==16})
    precondition(m.lanes[0].patch.kit?.slots.count==8 && !m.playing)
    precondition(synthDrops(m.sound.core)==0)
    view.openJetty()
    tick()
    precondition(m.name=="Jetty" && m.lanes[0].patch.kit?[1].level==82 && m.lanes[3].cells[0].gate != nil)
    view.select(0);view.changeEditor(.design);view.kitSlot=1
    try draw("jetty-mix")
    click(.kitTrim(0),0.8)
    precondition(m.lanes[0].patch.kit?[1].level==83 && m.lanes[0].patch.kit?[0].level==100)
    click(.kitReset);precondition(m.lanes[0].patch.kit?[1]==KitTrim())
    tick()
    print("Trial, compare, commit, cancel, kit replacement, polyphony, gate drag, curve edit, phrase, undo and all dial limits passed.")
}
