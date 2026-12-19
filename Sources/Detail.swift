import AppKit

extension Parameter {
    func value(_ lane:Lane,_ n:Int) -> Double {
        let c=lane.cells[n]
        switch self {
        case .gate:return log2(8*(c.gate ?? (lane.canHold ? lane.design.gate:1)))/9
        case .velocity: return c.velocity>0 ? c.velocity/1.2:(n==0 ? 1:n%4==0 ? 0.92:0.74)/1.2
        case .tone: return c.tone ?? lane.tone
        case .decay: return c.decay ?? lane.voice.tail
        case .nudge: return 0.5+c.nudge/0.9
        case .chance: return c.chance
        case .rolls: return Double(c.rolls)/8
        case .condition: return Double(c.condition+1)/4
        }
    }
    func set(_ cell:inout Cell,_ value:Double) {
        let f=max(0,min(1,value))
        switch self {
        case .gate:cell.gate=Dial.length(f)
        case .velocity: cell.velocity=max(0.02,1.2*f)
        case .tone: cell.tone=f
        case .decay: cell.decay=f
        case .nudge:
            let amount=(f-0.5)*0.9
            cell.nudge=abs(amount)<0.024 ? 0:amount
        case .chance: cell.chance=f
        case .rolls: cell.rolls=max(1,Int(ceil(f*8)))
        case .condition: cell.condition=max(0,Int(ceil(f*4))-1)
        }
    }
    func reset(_ cell:inout Cell) {
        switch self {
        case .gate:cell.gate=nil
        case .velocity: cell.velocity=0
        case .tone: cell.tone=nil
        case .decay: cell.decay=nil
        case .nudge: cell.nudge=0
        case .chance: cell.chance=1
        case .rolls: cell.rolls=1
        case .condition: cell.condition=0
        }
    }
    func display(_ lane:Lane,_ n:Int) -> String {
        let cell=lane.cells[n]
        switch self {
        case .gate:return Dial.beats(cell.gate ?? (lane.canHold ? lane.design.gate:1))
        case .condition: return ["All","Odd","Even","4th"][cell.condition]
        case .rolls: return "×\(cell.rolls)"
        case .nudge:
            let v=Int((cell.nudge*100).rounded())
            return (v>0 ? "+":"")+String(v)
        default: return String(Int((value(lane,n)*100).rounded()))
        }
    }
}

extension Surface {
    func detail(_ r:CGRect) {
        let lane=m.effective(selected), notes=editor == .notes
        let kit=lane.patch.kit != nil
        let margin=kit && notes ? 84.0:44.0
        let left=r.minX+margin, dx=(r.width-margin)/16, top=r.minY+24
        let height=r.height-28-(notes ? 0:17), step=lane.index(Int(m.position),m.origin)
        let dy=height/8
        if notes {
            let offset=upper && !kit ? 8:0
            for j in 0..<8 {
                let y=top+Double(7-j)*dy
                let pitch=m.noteName(j+offset,lane,selected)
                label(clipped(pitch,width:margin-8,size:11.5),left-8,y+dy/2,11,j==0 ? accent:muted,j==0,1,!kit)
                box(CGRect(x:left,y:y,width:r.width-margin,height:1),grid)
            }
            box(CGRect(x:left,y:top+height,width:r.width-margin,height:1),grid)
        } else {
            let labels:[String]
            switch parameter {
            case .gate: labels=["64","8","1","⅛"]
            case .nudge: labels=["Late","0","Early"]
            case .rolls: labels=["×8","×4","×1"]
            case .condition: labels=["4th","Even","Odd","All"]
            default: labels=["100","50","0"]
            }
            for (n,name) in labels.enumerated() {
                let f=Double(n)/Double(labels.count-1)
                label(name,left-8,top+5+(height-10)*f,11,muted,false,1)
            }
        }
        for j in 0..<16 {
            let n=page*16+j
            let rect=CGRect(x:left+dx*Double(j),y:top,width:dx,height:height)
            let a:Action=notes ? .pitch(n):.shape(n)
            target(rect,a)
            let hotCell=hover==a || (pressed != nil && paintStep==n)
            let now=m.playing && step==n
            let on=n<lane.length && lane.has(n)
            let fill=hotCell ? wash:now ? NSColor(0xffe5d8):n>=lane.length ? paper:j%4==0 ? face:white
            label(String(n+1),rect.midX,top-12,11,now ? hot:hotCell ? accent:muted,j%4==0,0.5,true)
            if notes {
                for k in 0..<8 {
                    let cell=CGRect(x:Double(rect.minX)+1,y:Double(rect.minY)+Double(k)*dy+1,width:dx-2,height:dy-1)
                    let rowDegree=7-k+(upper && !kit ? 8:0)
                    let degree=lane.cells[n].note ?? (kit ? 0:m.root)
                    let root=kit ? degree%8:degree
                    let written=on && (root==rowDegree || (lane.isNative && lane.cells[n].degrees.contains(rowDegree)))
                    let inside=hotCell && cell.contains(feel.pointer ?? .zero)
                    box(cell,written ? accent:inside ? NSColor(0xbccef8):fill,2)
                    if written && lane.isNative && !kit && root==rowDegree {
                        let grip=CGRect(x:cell.maxX-7,y:cell.minY,width:8,height:cell.height)
                        target(grip,.sustain(n))
                        box(CGRect(x:grip.midX,y:grip.minY+3,width:1.5,height:max(3,grip.height-6)),white.alpha(0.75),0.6)
                    }
                    if written && lane.cells[n].note == nil {
                        label("·",cell.midX,cell.midY,14,white,true,0.5)
                    }
                }
                if on && !kit && (lane.cells[n].degrees.contains(where:{ ($0>=8) != upper }) || ((lane.cells[n].note ?? m.root)>=8) != upper) {
                    label(upper ? "↓":"↑",rect.midX,upper ? rect.maxY-9:rect.minY+9,12,accent,true,0.5)
                }
            } else {
                let inner=rect.insetBy(dx:2,dy:0)
                box(inner,fill,3)
                if on {
                    let v=parameter.value(lane,n)
                    let base=parameter == .nudge ? 0.5:0
                    let h=max(2,abs(v-base)*height)
                    let y=inner.maxY-max(v,base)*height
                    box(CGRect(x:inner.minX,y:min(inner.maxY-h,y),width:inner.width,height:h),accent,3)
                }
                label(on ? parameter.display(lane,n):"–",inner.midX,inner.maxY+12,11,on ? black:muted,false,0.5,true)
                if parameter == .nudge {
                    box(CGRect(x:inner.minX,y:inner.midY,width:inner.width,height:1),muted)
                }
            }
            if now { box(CGRect(x:rect.minX+2,y:rect.minY-3,width:dx-4,height:2),hot) }
        }
        if notes && lane.isNative && !kit {
            for i in 0..<lane.length where lane.has(i) {
                let c=lane.cells[i]
                let span=c.gate ?? (lane.canHold ? lane.design.gate:1)
                guard span>1 else {continue}
                for d in c.degrees.isEmpty ? [m.root]:c.degrees where (d>=8)==upper {
                    let y=top+(7.5-Double(d%8))*dy
                    let start=left+dx*Double(i-page*16)
                    let a=max(left,start+dx),b=min(r.maxX,start+dx*span)
                    if b>a {
                        box(CGRect(x:a,y:y-3,width:b-a,height:6),accent.alpha(0.34),2)
                        box(CGRect(x:b-2,y:y-4,width:2,height:8),accent,0.8)
                    }
                }
            }
        }
    }

    func detailDrag(_ p:CGPoint) {
        let notes=editor == .notes
        guard let t=targets.first(where: { target in
            switch target.action {
            case .pitch,.shape: return p.x>=target.rect.minX && p.x<target.rect.maxX
            default: return false
            }
        }) else { return }
        let n:Int
        switch t.action { case .pitch(let i),.shape(let i): n=i; default:return }
        let value=max(0,min(1,(t.rect.maxY-p.y)/t.rect.height))
        let offset=upper && m.lanes[selected].patch.kit==nil ? 8:0
        let note=min(7,Int(value*8))+offset
        if hotCell==n, notes, lastPitch==note { return }
        let previous=hotCell ?? n
        let old=lastFraction ?? value
        let edit=parameter
        m.edit(selected) { lane in
            if notes && !erasing && n>=lane.length { lane.length=n+1 }
            for j in min(previous,n)...max(previous,n) {
                if erasing {
                    if notes { lane.set(j,false) }
                    else { edit.reset(&lane.cells[j]) }
                    continue
                }
                if !notes && (j>=lane.length || !lane.has(j)) { continue }
                let f=previous==n ? 1:Double(j-previous)/Double(n-previous)
                let amount=old+(value-old)*f
                lane.set(j,true)
                if notes { lane.cells[j].setNotes([min(7,Int(amount*8))+offset]) }
                else { edit.set(&lane.cells[j],amount) }
            }
        }
        if !erasing && !m.playing && n<m.lanes[selected].length && m.lanes[selected].has(n) && (hotCell != n || (notes && lastPitch != note)) {
            m.audition(selected,n)
        }
        lastFraction=value
        lastPitch=note
        paintStep=n
        hotCell=n
    }

    func arrangement(_ r:CGRect) {
        let x=r.minX,w=r.width
        let y=r.minY+18
        let barWidth=(w-96)/16
        label("Order",x,y,13,black,true)
        for j in 0..<16 {
            let rect=CGRect(x:x+64+barWidth*Double(j),y:y-14,width:barWidth-4,height:28).aligned
            let occupied=j<m.groove.order.count
            let active=m.chain && m.formIndex==j
            if occupied || j==m.groove.order.count { target(rect,.order(j)) }
            box(rect,active ? accent:hover == .order(j) ? wash:occupied ? white:face,4)
            if occupied {
                let n=m.groove.order[j]
                label(sections[n],rect.midX,rect.midY,13,active ? white:black,true,0.5)
            } else if j==m.groove.order.count { label("+",rect.midX,rect.midY,16,muted,false,0.5) }
        }
        button(CGRect(x:r.maxX-28,y:y-14,width:28,height:28),.shorten,"−")
        let rowH=(r.height-42)/4
        for n in 0..<4 {
            let mid=r.minY+42+rowH*(Double(n)+0.5)
            let bh=Layout.field
            button(CGRect(x:x,y:mid-bh/2,width:40,height:bh),.section(n),sections[n],m.section==n)
            // Four tiny rhythm rows show which sections differ before launch.
            let tw=(w-447)/64
            for (k,row) in m.bank[n].enumerated() {
                for step in 0..<64 {
                    let px=x+57+Double(step)*tw
                    let ink:NSColor=m.section==n ? accent:black
                    box(CGRect(x:px,y:mid-10+Double(k)*5,width:max(1,tw-1),height:4),
                        step>=row.length ? face:row.has(step) ? ink:grid)
                }
            }
            let base=r.maxX-293
            label("Δ",base-66,mid,12,muted)
            number(CGRect(x:base-54,y:mid-bh/2,width:46,height:bh),.degreeShift(n),m.degreeShift(n))
            let auto=m.groove.bars[n]==0
            let value=String(m.bars(n))+" bar"+(m.bars(n)==1 ? "":"s")
            button(CGRect(x:base,y:mid-bh/2,width:114,height:bh),.duration(n),auto ? "Auto · "+value:value,false,true)
            button(CGRect(x:base+122,y:mid-bh/2,width:86,height:bh),.duplicate(n),"Copy to",false,true)
            button(CGRect(x:base+216,y:mid-bh/2,width:77,height:bh),.addPart(n),"+ Order")
        }
    }
}
