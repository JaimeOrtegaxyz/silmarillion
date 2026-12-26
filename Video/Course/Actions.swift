import AppKit

// Script columns use one-based steps, zero-based pitch rows, and seconds within
// each lesson. The actual Surface and Machine perform every audible change.
func named(_ name:String) -> Action {
    if name.hasPrefix("duration") {return .duration(Int(String(name.last!))!)}
    if name.hasPrefix("copy") {return .duplicate(Int(String(name.last!))!)}
    if name.hasPrefix("order") {return .order(Int(String(name.last!))!)}
    switch name {
    case "bank":return .bankEntry(v.browser?.index ?? 0)
    case "chain":return .chain
    case "rowMenu":return .rowMenu
    case "cycle":return .cycle
    case "style":return .style
    case "material":return .material
    case "engine":return .engine
    case "field":return .field
    case "step":return .step(v.selected,4)
    case "preset":return .preset
    case "scale":return .scale
    case "rule":return .rule
    case "store":return .storeSound
    case "derive":return .derive
    case "slices":return .slices
    case "trim":return .trimTake
    case "wav":return .takeAudio
    case "midi":return .takeMIDI
    case "put":return .putTake
    case "print":return .printTake
    case "export":return .export
    default:fatalError("Unknown action: "+name)
    }
}
func preview(_ channel:Int,_ a:Double,_ b:Double,_ x:Double,_ y:Double,_ seconds:Double) {
    precondition(fingers[channel]==nil)
    v.select(channel)
    m.start(channel,channel,a,b,time)
    fingers[channel]=(time,seconds,a,b,x-a,y-b)
    mark(.pad(channel))
}
func change(_ action:Action,_ value:Int) {
    v.checkpoint();v.adjust(action,value);mark(action)
}
func perform(_ args:[String]) throws {
    let op=args[0], row=v.selected
    func n(_ i:Int=1) -> Int { Int(args[i])! }
    func f(_ i:Int) -> Double { Double(args[i])! }
    func yes(_ i:Int=1) -> Bool {n(i)==1}
    func selected(_ action:Action,_ value:Int) {v.choose(action,value);mark(action)}
    func hit(_ number:Int) {v.keyboard(true,number); activeKeys[number]=time+0.37;mark(.note(number))}
    switch op {
    case "load":playing(false);v.choose(.preset,n());mark(.preset)
    case "blank":v.blankScore();mark(.preset)
    case "help":v.help=n()>=0;v.helpPage=max(0,n());mark(.helpPage(n()))
    case "pad":v.select(n());mark(.padSelect(n()))
    case "play":playing(true);mark(.play)
    case "stop":playing(false);mark(.play)
    case "panic":m.panic();fingers.removeAll();message("0    Release all voices")
    case "chain":m.setChain(yes());mark(.chain)
    case "section":m.launch(n());mark(.section(n()))
    case "stage":v.toggleStage();mark(.focus)
    case "track":v.track=yes();mark(.track)
    case "wide":v.toggleWide();mark(.wide)
    case "solo":m.setSolo(m.solo==n() ? nil:n());mark(.mute(n()))
    case "mute":m.edit(n()){$0.voice.muted.toggle()};mark(.mute(n()))
    case "follow":v.follow=yes();mark(.follow)
    case "page":v.setPage(n());mark(.page(n()))
    case "tab":
        let e=Editor.allCases.first{$0.name.lowercased()==args[1]}!
        if e == .takes {v.editor=e} else {v.changeEditor(e)}
        mark(.tab(e))
    case "upper":v.upper=yes();mark(.upper)
    case "panel":v.inspectorTab=n();mark(.inspector(n()))
    case "key":hit(n())
    case "chord":chords=[n(),n(2)];for i in chords {v.keyboard(true,i)}
    case "release":for i in chords {v.keyboard(false,i)};chords=[]
    case "target":v.changeKeyTarget();mark(.keyTarget)
    case "hit":let x=(f(2)+0.5)/8;preview(n(),x,0.58,x,0.58,0.16)
    case "touch":preview(n(),f(2),f(3),f(4),f(5),f(6))
    case "bpm":change(.bpm,n())
    case "seed":change(.seed,n())
    case "kit":change(.kitTrim(n()),n(2))
    case "slot":v.kitSlot=n();v.hearSound(slot:n());mark(.playSlot(n()))
    case "tune":change(.tune,n())
    case "delay":change(.delay,n())
    case "offset":change(.degreeShift(n()),n(2))
    case "mode":v.editMode(n());mark(.mode(n()))
    case "global":v.toggleGlobalMode(n());mark(.mode(n()))
    case "axis":selected(.axis(n()),n(2))
    case "keep":v.commitHeld();mark(.commit)
    case "freeze":m.freeze(yes());mark(.freeze)
    case "menu":
        let a=named(args[1]); let fallback=CGRect(x:160,y:80,width:180,height:30)
        let t=v.targets.last{$0.action==a} ?? Target(rect:fallback,action:a)
        precondition(v.designMenu(t) || v.menu(for:t),"Missing menu \(args)")
        mark(a)
    case "pick":precondition(v.picker != nil);v.pickItem(n());marker=nil;menuRow=nil
    case "choose":selected(named(args[1]),n(2))
    case "indicate":v.picker?.focus(n());menuRow=n();markerAt=time
    case "dismiss":v.dismissMenu();menuRow=nil
    case "focus":mark(named(args[1]))
    case "slider","phraseDial":
        let a:Action=op=="slider" ? .slider(n()):.phraseDial(n())
        let target=Target(rect:CGRect(x:0,y:0,width:106,height:20),action:a)
        let p=CGPoint(x:3+f(2),y:10)
        if op=="slider" {v.checkpoint();v.drag(target,p)} else {v.editPhrase(target,p,n())}
        mark(a)
    case "sound","replace":
        v.openBrowser(row,slot:op=="replace" ? n():nil)
        v.chooseGroup(op=="replace" ? Family.drum.rawValue:n())
        let i=v.browser!.entries.firstIndex{$0.name==args[2]}!
        v.trySound(i);mark(.bankEntry(i))
    case "phrase":v.openBrowser(row,phrases:true);v.chooseGroup(n());v.trySound(n(2));mark(.bankEntry(n(2)))
    case "try":v.trySound(n());mark(.bankEntry(n()))
    case "compare":v.compareSound(yes());mark(.bankCompare)
    case "accept","cancel":precondition(v.browser != nil);v.closeBrowser(op=="accept");mark(.padSelect(row))
    case "row":v.rowAction(n());mark(.rowMenu)
    case "undo":precondition(!v.history.isEmpty);v.revertEdit();message("⌘ Z    Undo")
    case "redo":precondition(!v.future.isEmpty);v.redoEdit();message("⇧ ⌘ Z    Redo")
    case "point","add","set","erase":
        let index=n()-1, degree=op=="erase" ? (m.lanes[row].cells[index].note ?? 0):n(2)
        v.page=index/16;v.upper=degree>=8 && m.lanes[row].patch.kit==nil
        if op != "point" {v.checkpoint()}
        if op=="add" {v.changeStack(index,degree)}
        if op=="set" {m.edit(row){$0.set(index,true);$0.cells[index].setNotes([degree])}}
        if op=="erase" {m.edit(row){$0.set(index,false)}}
        mark(.pitch(index),(Double(degree%8)+0.5)/8)
    case "gate":
        let index=n()-1;v.checkpoint();m.edit(row){$0.cells[index].gate=f(2)}
        mark(v.editor == .notes ? .sustain(index):.shape(index))
    case "field":selected(.field,n())
    case "shape":
        let index=n()-1,p=v.parameter
        precondition(m.lanes[row].has(index),"No hit at \(args), chapter \(chapter) t=\(time)")
        v.checkpoint();m.edit(row){lane in
            switch p {
            case .condition:lane.cells[index].condition=n(2)-1
            case .rolls:lane.cells[index].rolls=n(2)
            case .nudge:lane.cells[index].nudge=f(2)/100
            default:p.set(&lane.cells[index],f(2)/100)
            }
        }
        mark(.shape(index),p.value(m.lanes[row],index))
    case "axisMotion":v.motionAxis=Motion(rawValue:n())!;mark(.curve(n()))
    case "curve":
        v.motionAxis=Motion(rawValue:n())!;let index=n(2)-1
        v.checkpoint();m.edit(row){$0.point(v.motionAxis,index,Double(args[3]))};mark(.motionPoint(index))
    case "clearCurve":v.checkpoint();m.edit(row){$0.removeCurve(v.motionAxis)};mark(.resetCurve)
    case "style":selected(.style,n())
    case "harmony":selected(.interval,n())
    case "engine":selected(.engine,n())
    case "material":selected(.material,n())
    case "route":v.choose(.routeMode,n());selected(.routeInput,n(2))
    case "dial":
        precondition(m.lanes[row].isNative && m.lanes[row].patch.kit==nil)
        v.checkpoint();m.edit(row){Dial(rawValue:n())!.set(f(2)/100,on:&$0)};mark(.design(n()))
    case "rule":v.select(n());v.inspectorTab=1;v.setSource(n(2),for:n());v.choose(.rule,n(3));v.adjust(.delay,n(4));mark(.rule)
    case "source":v.setSource(n()<0 ? nil:n(),for:row);mark(.source)
    case "pin":v.rowAction(9);mark(.pin)
    case "record":v.toggleRecording();mark(.record)
    case "catch":
        v.takeBars=n();let take=try Take.catchRecent(m,bars:n(),title:args[2])
        v.show(take,url:nil);mark(.take);message("Caught  \(take.info.bars) bars")
        precondition(take.info.bars==n(),"Missing complete bars at \(time)")
    case "cut":
        let b=v.selectedTake!.boundaries;v.cut=b[n()]..<b[n()+n(2)];mark(.trimTake)
        if takeStart != nil {takeStart=tick}
    case "listen":
        if yes() {playing(false);takeStart=tick} else {takeStart=nil};mark(.playTake)
    case "trim":m.edit(row){$0.patch.start=f(1);$0.patch.end=f(2)};mark(.trim(row,true))
    case "reverse":m.edit(row){$0.patch.reverse.toggle()};mark(.reverse)
    case "saveTake":
        let folder=file("Live cut");try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
        try v.selectedTake!.cropped(v.cut).save(in:folder);message("Kept the selected performance")
    case "restore":try restore(n())
    case "save":m.title=args[1].replacingOccurrences(of:"-",with:" ");try save(args[1]);message("Saved  ·  "+m.name)
    case "export":
        let folder=file("Export");try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
        precondition(m.totalBars==16 && m.bpm==120)
        try Bounce(pattern:Pattern(m),bars:m.totalBars,arrangement:true).render(into:folder)
        if !check {
            for name in exports {
                let bytes=try Data(contentsOf:folder.appendingPathComponent(name+".wav")).dropFirst(Wave.headerBytes)
                let values=bytes.withUnsafeBytes{ Array($0.bindMemory(to:Float.self)) }
                precondition(values.count==32*rate*2);buses.append(values)
            }
        }
    case "files":libraryIndex=n()
    case "master","stems":
        if sourceMix==nil {mixStart=tick}
        sourceMix=op=="master" ? 0:n()
    case "live":libraryIndex=nil;sourceMix=nil
    default:fatalError("Unknown command \(args)")
    }
}
