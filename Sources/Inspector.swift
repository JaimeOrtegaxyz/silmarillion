import AppKit

extension Surface {
    func segmented(_ r:CGRect,_ names:[String],_ index:Int,_ action:(Int)->Action) {
        box(r,grid.alpha(0.58),6)
        let width=(r.width-4)/Double(names.count)
        for (i,name) in names.enumerated() {
            let rect=CGRect(x:r.minX+2+width*Double(i),y:r.minY+2,width:width,height:r.height-4)
            let a=action(i)
            target(rect,a)
            if i==index { box(rect,white,4) }
            else if hover==a { box(rect,white.alpha(0.47),4) }
            label(name,rect.midX,rect.midY,12,i==index ? accent:black,i==index,0.5)
        }
    }
    func mapping(_ r:CGRect) {
        let x=r.minX,w=r.width
        let mode=m.mode(selected)
        label("Pad "+padKeys[selected],x,r.minY+12,14,black,true)
        if m.gestures.values.contains(where: { $0.generated != nil }) {
            button(CGRect(x:r.maxX-168,y:r.minY,width:78,height:24),.commit,"Keep   V")
        } else if m.groove.playMode==2 {
            label("Linked",r.midX,r.minY+12,12,accent,true,0.5)
        }
        button(CGRect(x:r.maxX-84,y:r.minY,width:84,height:24),.freeze,"⇧ Repeat",m.repeating)
        let gap=min(15,max(6,(r.height-120)/3))
        let modes=CGRect(x:x,y:r.minY+24+gap,width:w,height:28)
        segmented(modes,w<245 ? ["Beat","Notes","Link","Blend"]:Machine.modes,mode) { .mode($0) }
        let spacing=min(46,(r.maxY-modes.maxY-gap)/2)
        for i in 0...1 {
            let y=modes.maxY+gap+spacing*(Double(i)+0.5)
            label(i==0 ? "↔":"↕",x+7,y,16,muted,false,0.5)
            label(i==0 ? "Horizontal":"Vertical",x+22,y,13,muted)
            if mode==0 {
                button(CGRect(x:x+98,y:y-13,width:w-98,height:26),.axis(i),m.mapping(selected)[i].name,false,true)
            } else {
                let names=mode==1 ? [m.lanes[selected].patch.kit != nil ? "Kit sound":"Pitch / slice","Tone + force"]:mode==2 ? ["Separation","Borrow hits"]:["To "+sections[m.blendSection],"Thin / fill"]
                label(names[i],x+106,y,13,black,true)
            }
        }
    }

    func inspector(_ r:CGRect) {
        let x=r.minX,w=r.width
        let lane=m.effective(selected),v=lane.voice
        box(CGRect(x:x,y:r.minY,width:w,height:1),grid)
        let dy=min(44,(r.height-44)/6)
        let y=r.minY+44+dy/2
        let height=min(28,dy-4)
        segmented(CGRect(x:x,y:r.minY+9,width:w,height:28),["Sound","Rules","Groove"],inspectorTab) { .inspector($0) }
        func field(_ title:String,_ row:Int,_ a:Action,_ value:String) {
            label(title,x,y+dy*Double(row))
            button(CGRect(x:x+64,y:y+dy*Double(row)-height/2,width:w-64,height:height),a,value,false,true)
        }
        func pair(_ row:Int,_ a:Action,_ title:String,_ active:Bool,_ b:Action,_ other:String,_ on:Bool) {
            let rect=CGRect(x:x,y:y+dy*Double(row)-height/2,width:(w-6)/2,height:height)
            button(rect,a,title,active)
            button(rect.offsetBy(dx:rect.width+6,dy:0),b,other,on)
        }
        switch inspectorTab {
        case 0:
            let sample=lane.instrument(selected) == .sample
            if sample {
                pair(0,.importSample,"Load…",false,.reverse,"Reverse",lane.patch.reverse)
            } else {
                field(lane.patch.kit==nil ? "Voice":"Kit",0,.instrument(selected),clipped(m.name(selected),width:w-97,size:13))
            }
            slider(0,x,y+dy,w)
            slider(1,x,y+2*dy,w)
            slider(7,x,y+3*dy,w)
            slider(2,x,y+4*dy,w)
            let bottom=y+dy*5
            label("Tune",x,bottom)
            number(CGRect(x:x+44,y:bottom-height/2,width:50,height:height),.tune,lane.patch.tune)
            if sample {
                button(CGRect(x:x+102,y:bottom-height/2,width:w-102,height:height),.slices,
                       lane.patch.fitBars.map { "Fit \($0) bar"+($0==1 ? "":"s") } ?? (lane.patch.slices==1 ? "One shot":"\(lane.patch.slices) slices"),false,true)
            } else {
                button(CGRect(x:x+103,y:bottom-height/2,width:w-103,height:height),.contour,
                       Machine.contours[v.contour],false,true)
            }
        case 1:
            let connected=v.rule != 0
            field("Rule",0,.rule,Machine.rules[v.rule])
            let name=connected ? padKeys[v.source]+"  "+m.name(v.source):"None"
            field("Source",1,.source,name)
            if connected {
                label("Delay",x,y+2*dy)
                number(CGRect(x:x+64,y:y+2*dy-height/2,width:50,height:height),.delay,v.delay)
                label("steps",x+125,y+2*dy,12,muted)
            } else {
                label("Drag a row name onto another row",x,y+2*dy,12,muted)
            }
            slider(6,x,y+3*dy,w)
            pair(4,.pin,"Pin",lane.patch.pinned,.solo,"Solo",m.solo==selected)
            pair(5,.clear,"Clear row",false,.rowMenu,"Row edits…",false)
        default:
            slider(8,x,y,w)
            slider(9,x,y+dy,w)
            let sy=y+2*dy
            label("Seed",x,sy)
            number(CGRect(x:x+62,y:sy-height/2,width:65,height:height),.seed,m.groove.seed)
            button(CGRect(x:x+134,y:sy-height/2,width:w-134,height:height),.reroll,"Reroll")
            field("Scatter",3,.cycle,m.groove.cycle==0 ? "Evolve":"Every \(m.groove.cycle) bar"+(m.groove.cycle==1 ? "":"s"))
            slider(10,x,y+4*dy,w)
            slider(11,x,y+5*dy,w)
        }
    }
}
