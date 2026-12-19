import AppKit

extension Surface {
    func mapping(_ r:CGRect) {
        let mode=m.mode(selected)
        let first=CGRect(x:r.minX,y:r.minY,width:r.width,height:30)
        label("Pad "+padKeys[selected],r.minX,first.midY,14,black,true)
        if m.gestures.values.contains(where:{ $0.generated != nil }) {
            button(CGRect(x:r.maxX-175,y:r.minY,width:76,height:30),.commit,"Keep",key:.letter("V"))
        } else if m.groove.playMode==2 {
            label("Linked",r.maxX-105,first.midY,12,muted,false,1)
        }
        button(CGRect(x:r.maxX-92,y:r.minY,width:92,height:30),.freeze,"Repeat",m.repeating,key:.shift)
        let gap=min(16,max(6,floor((r.height-128)/3)))
        let controls=CGRect(x:r.minX,y:first.maxY+gap,width:r.width,height:30)
        segmented(controls,Machine.modes,mode) { .mode($0) }
        let remaining=r.maxY-controls.maxY-gap
        let dy=remaining/2
        let input=r.minX+106
        for i in 0...1 {
            let cy=snap(controls.maxY+gap+dy*(Double(i)+0.5))
            label(i==0 ? "X":"Y",r.minX+6,cy,11,muted,true,0.5,true)
            label(i==0 ? "Horizontal":"Vertical",r.minX+21,cy,13,secondary)
            if mode==0 {
                button(CGRect(x:input,y:cy-14,width:r.maxX-input,height:28),.axis(i),m.mapping(selected)[i].name,false,true)
            } else {
                let horizontal=m.lanes[selected].patch.kit != nil ? "Kit sound":"Pitch / slice"
                let names=mode==1 ? [horizontal,"Tone + force"]:mode==2 ? ["Separation","Borrow hits"]:["To "+sections[m.blendSection],"Thin / fill"]
                label(names[i],input+10,cy,13,black,true)
            }
        }
    }

    func inspector(_ r:CGRect) {
        let x=r.minX,w=r.width
        let lane=m.effective(selected),v=lane.voice
        let dy=(r.height-36)/6
        let y=r.minY+36+dy/2
        let height=Layout.field
        segmented(CGRect(x:x,y:r.minY,width:w,height:30),["Sound","Rules","Groove"],inspectorTab) { .inspector($0) }
        func field(_ title:String,_ row:Int,_ a:Action,_ value:String) {
            label(title,x,y+dy*Double(row),13,secondary)
            button(CGRect(x:x+72,y:y+dy*Double(row)-height/2,width:w-72,height:height),a,value,false,true)
        }
        func pair(_ row:Int,_ a:Action,_ title:String,_ active:Bool,_ b:Action,_ other:String,_ on:Bool) {
            let rect=CGRect(x:x,y:y+dy*Double(row)-height/2,width:(w-6)/2,height:height)
            button(rect,a,title,active)
            button(rect.offsetBy(dx:rect.width+6,dy:0),b,other,on,b == .rowMenu)
        }
        switch inspectorTab {
        case 0:
            let sample=lane.instrument(selected) == .sample
            if sample {
                pair(0,.importSample,"Load…",false,.reverse,"Reverse",lane.patch.reverse)
            } else {
                field(lane.patch.kit==nil ? "Voice":"Kit",0,.instrument(selected),m.name(selected))
            }
            slider(0,x,y+dy,w)
            slider(1,x,y+2*dy,w)
            slider(7,x,y+3*dy,w)
            slider(2,x,y+4*dy,w)
            let bottom=y+dy*5
            label("Tune",x,bottom,13,secondary)
            number(CGRect(x:x+72,y:bottom-height/2,width:48,height:height),.tune,lane.patch.tune)
            if sample {
                button(CGRect(x:x+128,y:bottom-height/2,width:w-128,height:height),.slices,
                       lane.patch.fitBars.map { "Fit \($0) bar"+($0==1 ? "":"s") } ?? (lane.patch.slices==1 ? "One shot":"\(lane.patch.slices) slices"),false,true)
            } else {
                button(CGRect(x:x+128,y:bottom-height/2,width:w-128,height:height),.contour,
                       Machine.contours[v.contour],false,true)
            }
        case 1:
            let connected=v.rule != 0
            field("Rule",0,.rule,Machine.rules[v.rule])
            let name=connected ? padKeys[v.source]+"  "+m.name(v.source):"None"
            field("Source",1,.source,name)
            if connected {
                label("Delay",x,y+2*dy,13,secondary)
                number(CGRect(x:x+72,y:y+2*dy-height/2,width:52,height:height),.delay,v.delay)
                label("steps",x+134,y+2*dy,12,muted)
            } else {
                label("Drag a row name onto another row",x,y+2*dy,12,muted)
            }
            slider(6,x,y+3*dy,w)
            pair(4,.pin,"Pin",lane.patch.pinned,.solo,"Solo",m.solo==selected)
            pair(5,.clear,"Clear row",false,.rowMenu,"Row edits",false)
        default:
            slider(8,x,y,w)
            slider(9,x,y+dy,w)
            let sy=y+2*dy
            label("Seed",x,sy,13,secondary)
            number(CGRect(x:x+72,y:sy-height/2,width:65,height:height),.seed,m.groove.seed)
            button(CGRect(x:x+145,y:sy-height/2,width:w-145,height:height),.reroll,"Reroll")
            field("Scatter",3,.cycle,m.groove.cycle==0 ? "Evolve":"Every \(m.groove.cycle) bar"+(m.groove.cycle==1 ? "":"s"))
            slider(10,x,y+4*dy,w)
            slider(11,x,y+5*dy,w)
        }
    }
}
