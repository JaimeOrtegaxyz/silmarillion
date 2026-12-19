import AppKit

enum Dial:Int,CaseIterable {
    case gate, response, attack, texture, drift, width, drive, layer, scan, window, amount, space
    func name(_ lane:Lane)->String {
        switch self {
        case .gate:return "Gate"
        case .response:return lane.design.play.parameter
        case .texture:return lane.patch.sound?.textureName ?? "Texture"
        case .attack:return "Attack"
        case .drift:return "Drift"
        case .width:return "Width"
        case .drive:return "Drive"
        case .layer:return "Blend"
        case .scan:return "Scan"
        case .window:return "Grain"
        case .amount:return "Amount"
        case .space:return "Room"
        }
    }
    func position(_ lane:Lane)->Double {
        let d=lane.design
        return [log2(8*d.gate)/9,d.response,d.attack,d.texture,d.drift,d.width,d.drive,
                d.layer,d.scan,d.window,lane.route.amount,d.space][rawValue]
    }
    static func length(_ x:Double)->Double {
        let steps=pow(2,x*9)/8
        if steps>8 { return steps.rounded() }
        return max(0.125,(steps*8).rounded()/8)
    }
    static func beats(_ steps:Double)->String {String(format:"%.3g",steps)}
    func text(_ lane:Lane)->String {
        let x=position(lane)
        switch self {
        case .gate:return Self.beats(lane.design.gate)
        case .attack: return x<0.04 ? "Fast":String(format:"%.0f ms",3700*x*x*x)
        case .window: return String(format:"%.0f ms",18+(lane.design.reel.rawValue<2 ? 820:370)*x*x)
        default:return String(Int((x*100).rounded()))
        }
    }
    func set(_ x:Double,on l:inout Lane) {
        switch self {
        case .gate:l.design.gate=Self.length(x)
        case .attack:l.design.attack=x
        case .response:l.design.response=x
        case .texture:l.design.texture=x
        case .drift:l.design.drift=x
        case .width:l.design.width=x
        case .drive:l.design.drive=x
        case .layer:l.design.layer=x
        case .scan:l.design.scan=x
        case .window:l.design.window=x
        case .amount:l.route.amount=x
        case .space:l.design.space=x
        }
    }
}

extension Surface {
    func workshop(_ r:CGRect) {
        let l=m.effective(selected)
        if let kit=l.patch.kit {kitEditor(r,kit);return}
        if !l.isNative {
            let noun=l.instrument(selected) == .sample ? "Sample":"Classic voice"
            label(noun+"   ·   "+m.name(selected),r.midX,r.midY-42,14,black,true,0.5)
            label("Choose a new voice to layer sounds, sustain notes or connect pads.",r.midX,r.midY-14,13,muted,false,0.5)
            button(CGRect(x:r.midX-77,y:r.midY+12,width:154,height:30),.instrument(selected),"Browse sounds",true)
            return
        }
        let d=l.design,link=l.route
        let gap=r.width<725 ? 14.0:22.0
        let w=(r.width-3*gap)/4
        let step=(r.height-26)/5
        let h=Layout.field
        let top=r.minY+25
        func cell(_ col:Int,_ row:Int)->CGRect {
            CGRect(x:r.minX+Double(col)*(w+gap),y:top+(Double(row)+0.5)*step-h*0.5,width:w,height:h).aligned
        }
        func dial(_ col:Int,_ row:Int,_ dial:Dial,_ disabled:Bool=false) {
            let rect=cell(col,row)
            let action=Action.design(dial.rawValue)
            let value=dial.position(l)
            let active = !disabled && (isOver(action) || engaged(action))
            let ink=disabled ? muted.alpha(0.72):active ? accent:secondary
            let name=dial.name(l),reading=dial.text(l)
            let rail:CGRect
            if step<36 {
                let leftWidth=col==1 ? max(42,ceil(measure(l.instrument(selected).textureName,12))+7):col==0 ? 55.0:col==3 ? 50.0:41.0
                let rightWidth=col==2 || col==0 ? 46.0:29.0
                rail=CGRect(x:rect.minX+leftWidth,y:rect.minY,width:rect.width-leftWidth-rightWidth,height:rect.height)
                label(name,rect.minX,rect.midY,12,ink)
                label(reading,rect.maxX,rect.midY,11,active ? accent:ink,false,1,true)
            } else {
                let top=rect.midY-8
                rail=CGRect(x:rect.minX,y:top+4,width:rect.width,height:23)
                label(name,rect.minX,top,13,ink)
                label(reading,rect.maxX,top,12,active ? accent:ink,false,1,true)
            }
            if !disabled {target(rail.height(min(28,step-2)),action)}
            fader(rail,value,action,disabled:disabled)
        }
        for (j,title) in ["Play","Source","Grains","Routing"].enumerated() {
            let x=cell(j,0).minX
            if j>0 {box(CGRect(x:x-gap/2,y:r.minY+8,width:1,height:step*5+13),grid)}
            label(title,x,r.minY+12,13,black,true)
        }
        button(cell(0,0),.style,d.play.name,false,true)
        button(cell(0,1),.interval,d.harmony.name,false,true)
        dial(0,2,.attack)
        dial(0,3,.gate,!d.play.gated)
        if d.play != .hit && d.play != .hold { dial(0,4,.response) }
        else {label(d.play == .hold ? "Gate in 16ths":"One stroke per note",cell(0,4).minX,cell(0,4).midY,12,muted)}
        button(cell(1,0),.engine,l.instrument(selected).name,false,true)
        dial(1,1,.texture);dial(1,2,.drift);dial(1,3,.width);dial(1,4,.drive)
        button(cell(2,0),.material,d.reel.name,false,true)
        dial(2,1,.layer);dial(2,2,.scan);dial(2,3,.window)
        button(cell(2,4),.audition,"Listen")
        button(cell(3,0),.routeMode,link.mode.name,false,true)
        if link.mode == .off {label("No input",cell(3,1).minX+8,cell(3,1).midY,12,muted)}
        else {
            let title=padKeys[link.input]+"   "+m.name(link.input)
            button(cell(3,1),.routeInput,clipped(title,width:w-33,size:13),false,true)
        }
        dial(3,2,.amount,link.mode == .off);dial(3,3,.space)
        button(cell(3,4),.storeSound,"Save sound…")
    }
    private func kitEditor(_ r:CGRect,_ kit:Kit) {
        let gap=layoutMetrics.compact ? 8.0:12.0
        let w=(r.width-gap*3)/4,h=(Double(r.height)-56-gap)/2
        for i in 0..<8 {
            let x=r.minX+Double(i%4)*(gap+w),y=r.minY+7+Double(i/4)*(h+gap)
            let cell=CGRect(x:x,y:y,width:w,height:h).aligned
            let listen=Action.playSlot(i), pick=Action.slot(i)
            let down=held.contains(noteKeys[i].lowercased()) || pressed?.action==listen
            let lit=Int(synthLastDegree(m.sound.core,Int32(selected)))%8==i && now-last[selected]<0.15
            let pickSlot=kitSlot==i
            outline(cell,pickSlot || hover==listen ? wash:white,down || pickSlot ? accent:lit ? hot:grid,6)
            target(cell,listen)
            let key=CGRect(x:x+10,y:cell.midY-21,width:22,height:20).aligned
            box(key,lit ? hot:down || pickSlot ? accent:face,4)
            label(noteKeys[i],key.midX,key.midY,12,lit || down || pickSlot ? white:black,true,0.5,true)
            label(clipped(kit.slots[i].name,width:w-76,size:14),x+39,key.midY,13,down ? accent:black,true)
            let trim=kit[i]
            let level=trim.level==0 ? "Muted":trim.level != 100 ? "   "+String(trim.level)+"%":""
            label(trim.level==0 ? level:kit.slots[i].model.name+level,x+39,cell.midY+11,12,muted)
            let change=CGRect(x:cell.maxX-34,y:cell.midY-15,width:28,height:30)
            target(change,pick)
            if hover==pick {box(change,wash,4)}
            chevron(change.midX,change.midY,hover==pick ? accent:muted)
        }
        let y=r.maxY-17
        let mix=kit[kitSlot]
        let inset=min(128,max(82,r.width-539))
        label(clipped(noteKeys[kitSlot]+"   "+kit.slots[kitSlot].name,width:inset-12,size:14),r.minX,y,13,accent,true)
        let spacing=min(118,(r.width-inset-190)/3)
        for (j,title) in ["Level","Tune","Pan"].enumerated() {
            let x=r.minX+inset+Double(j)*spacing
            label(title,x,y,12,black)
            number(CGRect(x:x+36,y:y-14,width:55,height:28),.kitTrim(j),[mix.level,mix.tune,mix.pan][j])
        }
        button(CGRect(x:r.minX+inset+spacing*3,y:y-14,width:65,height:28),.kitReset,"Reset")
        button(CGRect(x:r.maxX-106,y:y-14,width:106,height:28),.storeSound,"Save kit…")
    }
    func editDesign(_ t:Target,_ p:CGPoint,_ id:Int) {
        let x=faderValue(p.x,in:t.rect)
        m.edit(selected) { Dial.allCases[id].set(x,on:&$0) }
        feel.until=now+0.15
    }
    func designMenu(_ t:Target)->Bool {
        let l=m.lanes[selected],d=l.design
        switch t.action {
        case .style:popup(t,Articulation.allCases.map(\.name),d.play.rawValue)
        case .engine:popup(t,Array(Timbre.allCases.dropFirst(9)).map(\.name),l.instrument(selected).rawValue-9)
        case .interval:popup(t,Harmony.allCases.map(\.name),d.harmony.rawValue)
        case .material:popup(t,Material.allCases.map(\.name),d.reel.rawValue)
        case .routeMode:popup(t,Coupling.allCases.map(\.name),l.route.mode.rawValue)
        case .routeInput:popup(t,rowNames(),l.route.input)
        default:return false
        }
        return true
    }
    func designChoice(_ a:Action,_ n:Int)->Bool {
        switch a {
        case .style,.engine,.interval,.material,.routeMode,.routeInput:break
        default:return false
        }
        checkpoint()
        m.edit(selected) { lane in
            switch a {
            case .style:lane.design.play=Articulation.allCases[n]
            case .interval:lane.design.harmony=Harmony.allCases[n]
            case .engine:
                lane.patch.sound=Timbre.allCases[n+9];lane.patch.label=nil
            case .material:
                lane.design.reel=Material.allCases[n]
                if lane.design.layer==0 {lane.design.layer=0.38}
            case .routeMode:
                let input=lane.connection?.input ?? (selected==0 ? 1:0)
                lane.route=Connection(mode:Coupling.allCases[n],input:input,amount:lane.route.amount)
            case .routeInput:lane.route.input=n
            default:break
            }
        }
        if a == .style && m.lanes[selected].canHold {
            m.groove.padModes[selected]=1;rowKeys=true
        }
        if !m.playing && a != .routeInput && a != .routeMode { hearSound() }
        return true
    }
}
