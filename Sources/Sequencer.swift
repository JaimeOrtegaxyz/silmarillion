import AppKit

extension Surface {
    // Typeset the navigation before allocating controls. The controls shrink
    // to icon variants only when the labels would run into the page strip.
    func drawEditor(_ r:CGRect) {
        let bar=CGRect(x:r.minX,y:r.minY,width:r.width,height:30)
        let compact=r.width<730
        let size=compact ? 12.0:13.0
        let spacing=compact ? 13.0:r.width<835 ? 16:20
        var x=r.minX
        for tab in Editor.allCases {
            let name=tab.name,w=ceil(measure(name,size,true))
            let rect=CGRect(x:x,y:bar.minY,width:w,height:bar.height)
            let a=Action.tab(tab)
            target(rect.insetBy(dx:-spacing/2,dy:0),a)
            if editor==tab {
                box(CGRect(x:x,y:bar.maxY-2,width:w,height:2),black,1)
            }
            let ink=editor==tab ? black:isOver(a) ? accent:muted
            label(name,x,bar.midY,size,ink,true)
            if tab == .takes && selectedTake != nil && editor != tab {
                dot(CGPoint(x:rect.maxX+4,y:rect.minY+7),2,accent)
            }
            x+=w+spacing
        }
        let y=bar.minY+1
        let field=Layout.field
        func control(_ x:Double,_ width:Double)->CGRect {CGRect(x:x,y:y,width:width,height:field)}
        let paged=editor == .steps || editor == .notes || editor == .shape || editor == .motion
        var trailing=r.maxX
        if paged {
            let remaining=trailing-x
            let mini=remaining<385
            let pw=mini ? 21.0:25.0
            let fw=mini ? 30.0:67.0
            let start=trailing-fw-8-4*pw
            let pages=control(start,4*pw)
            for j in 0...3 {
                let rect=pages.column(j,of:4,gap:0)
                let written=m.lanes.contains { $0.length>16*j }
                let active=j==page
                target(rect,.page(j))
                if active || isOver(.page(j)) {box(rect.insetBy(dx:1,dy:1),active ? wash:face,5)}
                label(String(j+1),rect.midX,rect.midY,12,active ? accent:written ? black:muted,active,0.5,true)
                if m.playing && m.partBar%4==j {
                    box(CGRect(x:rect.midX-3,y:rect.maxY-4,width:6,height:2),hot,1)
                }
            }
            button(control(trailing-fw,fw),.follow,mini ? "→":"Follow",follow)
            trailing=start-8
        }
        let origin=x
        func next(_ w:Double)->CGRect {defer {x+=w+6};return control(x,w)}
        switch editor {
        case .steps:
            button(next(76),.phrases,"Phrases")
            if trailing-x>=98 {button(next(98),.rowMenu,"Row edits",false,true)}
            else {button(next(34),.rowMenu,"•••")}
        case .notes,.shape,.motion,.design:
            button(next(42),.laneMenu,padKeys[selected],false,true)
            if editor == .notes && m.lanes[selected].patch.kit==nil {
                button(next(68),.upper,upper ? "9 – 16":"1 – 8",upper)
            } else if editor == .shape {
                button(next(93),.field,parameter.name,false,true)
                if trailing-x>=60 {button(next(60),.resetField,"Reset")}
            } else if editor == .design {
                button(control(trailing-148,148),.instrument(selected),m.name(selected),false,true)
            }
        case .form:
            label("\(m.totalBars) bars",r.maxX-103,bar.midY,13,muted,false,1)
            button(control(r.maxX-89,89),.chain,m.chain ? "Chain on":"Chain off",m.chain)
        case .takes:
            button(control(r.maxX-225,129),.takeLength,
                   takeBars==0 ? "Recent audio":"Last \(takeBars) bar"+(takeBars==1 ? "":"s"),false,true)
            button(control(r.maxX-88,88),.take,"Catch",true,key:.letter("C"))
        }
        if paged && trailing-x>49 {label("Page",trailing,bar.midY,12,muted,false,1)}
        if x>origin {box(CGRect(x:origin-spacing/2,y:bar.midY-8,width:1,height:16),grid)}
        let top=bar.maxY+8
        let body=CGRect(x:r.minX,y:top,width:r.width,height:r.maxY-top)
        switch editor {
        case .steps:sequencer(body)
        case .notes,.shape:detail(body)
        case .motion:curves(body)
        case .design:workshop(body)
        case .form:arrangement(body)
        case .takes:takes(body)
        }
    }

    func sequencer(_ r:CGRect) {
        let compact=r.width<710
        let labelWidth=compact ? 94.0:110.0
        let numbers=compact ? 135.0:154.0
        let header=27.0
        let content=CGRect(x:r.minX,y:r.minY+header,width:r.width,height:r.height-header)
        let columns=CGRect(x:r.maxX-numbers,y:r.minY,width:numbers,height:r.height)
        let gridX=r.minX+labelWidth
        let spacing=compact ? 10.0:14.0
        let gridW=columns.minX-spacing-gridX
        let gutter=compact ? 4.0:6.0
        let cellGap=compact ? 2.0:3.0
        let stepWidth=(gridW-3*gutter)/16
        let pos=Int(m.position),origin=m.origin
        let labelY=r.minY+11
        func stepColumn(_ j:Int,_ row:CGRect)->CGRect {
            let x=gridX+stepWidth*Double(j)+gutter*Double(j/4)
            return CGRect(x:x,y:row.minY,width:stepWidth,height:row.height).aligned
        }
        func control(_ j:Int,_ y:Double)->CGRect {
            let col=columns.column(j,of:3,gap:compact ? 5:7)
            return CGRect(x:col.minX,y:y-14,width:col.width,height:28).aligned
        }
        let highlight:Int?
        if case .step(_,let j)=hover,picker==nil {highlight=j%16} else {highlight=nil}
        label("Voice",r.minX+2,labelY,12,muted)
        for j in 0..<16 {
            let col=stepColumn(j,r)
            let current=m.playing && pos%16==j
            let color=current ? hot:highlight==j ? accent:j%4==0 ? secondary:muted
            label(String(j+1+page*16),col.midX,labelY,11,color,j%4==0 || current,0.5,true)
            if current || j==highlight {
                box(CGRect(x:col.minX+3,y:r.minY+21,width:col.width-6,height:2),color,1)
            }
        }
        for (n,text) in ["Steps","Hits","Shift"].enumerated() {
            label(text,control(n,0).midX,labelY,12,muted,false,0.5)
        }
        for i in 0..<4 {
            let l=m.effective(i),v=l.voice,src=m.effective(v.source)
            let row=CGRect(x:Double(r.minX),y:Double(content.minY)+Double(i)*Double(content.height)/4,width:Double(r.width),height:Double(content.height)/4).aligned
            let mid=row.midY
            rows[i]=row
            let chosen=i==selected
            if chosen {box(row.insetBy(dx:-7,dy:1),wash,6)}
            let mute=CGRect(x:r.minX,y:mid-12,width:24,height:24)
            target(mute,.mute(i))
            let solo=m.solo==i
            let fill=solo ? accent:v.muted ? black:isOver(.mute(i)) ? face:white
            outline(mute,fill,solo ? accent:v.muted ? black:edge,5)
            label(solo ? "S":"M",mute.midX,mid,11,solo || v.muted ? white:secondary,true,0.5,true)
            let nameRect=CGRect(x:mute.maxX+3,y:row.minY,width:gridX-mute.maxX-5,height:row.height)
            target(nameRect,.select(i))
            let nameWidth=nameRect.width-(l.patch.pinned ? 16:8)
            let size=compact ? 12.0:13.0
            let name=clipped(m.name(i),width:nameWidth,size:size,strong:true)
            label(name,nameRect.minX+5,mid,size,chosen || isOver(.select(i)) ? accent:black,true)
            if l.patch.pinned {dot(CGPoint(x:gridX-8,y:mid),2,accent)}
            let step=l.index(pos,origin)
            for j in 0..<16 {
                let n=page*16+j
                let rect=stepColumn(j,row)
                let ch=min(74,row.height-10)
                let cell=rect.height(ch).insetBy(dx:cellGap*0.5,dy:0).aligned
                let action=Action.step(i,n)
                target(rect,action)
                let filled=isOver(action)
                if n>=l.length {
                    box(CGRect(x:rect.midX-3,y:mid-0.5,width:6,height:1),filled ? accent:edge)
                    if filled {box(CGRect(x:rect.midX-0.5,y:mid-3,width:1,height:6),accent)}
                    continue
                }
                let on=l.has(n)
                let ref=src.index(pos-step+n-v.delay,origin)
                let match=src.has(ref)
                let skip=v.rule==2 && match && on
                let answer=v.rule==1 && match && !on
                let quiet=v.muted || (m.solo != nil && !solo)
                let color=quiet ? NSColor(0xbabdb8):chosen ? accent:black
                let empty=chosen ? white:n%4==0 ? NSColor(0xdfe1dc):NSColor(0xe9eae6)
                box(cell,filled ? NSColor(0xd3defa):empty,3)
                if on {
                    let c=l.cells[n]
                    // Keep a fixed reading line for the pitch. The part above
                    // the label displays the dynamic range, even at low levels.
                    let band=c.note != nil && c.rolls==1 ? 14.0:0
                    let height=c.velocity == 0 ? cell.height:max(4,snap(band+(cell.height-band)*min(1,c.velocity/1.2)))
                    let key=CGRect(x:cell.minX,y:cell.maxY-height,width:cell.width,height:height)
                    for index in 0..<c.rolls {
                        let stroke=key.column(index,of:c.rolls,gap:1)
                        box(stroke,skip ? grid:filled ? color.alpha(0.73):color,min(3,stroke.width/3))
                    }
                    if skip || (v.rule==3 && match) {
                        box(CGRect(x:cell.minX+3,y:mid-1,width:cell.width-6,height:2),skip ? black:hot)
                    } else if let degree=c.note,c.rolls==1 {
                        let title=l.patch.kit != nil ? noteKeys[degree%8]:m.noteName(degree,l,i)
                        let font=cell.width<24 ? 9.5:10.5
                        let baseline=cell.maxY-min(11,cell.height*0.32)
                        if measure(title,font,true,true)<cell.width-1 {
                            label(title,cell.midX,baseline,font,quiet ? black:white,true,0.5,true)
                        }
                        if c.stack != nil {
                            box(CGRect(x:cell.minX+4,y:cell.maxY-3,width:cell.width-8,height:1.25),white.alpha(0.75),0.5)
                        }
                    }
                    if c.chance<1 || c.condition != 0 {
                        dot(CGPoint(x:cell.maxX-3,y:cell.maxY-3),2,hot)
                    }
                }
                if answer {dot(CGPoint(x:cell.midX,y:mid),min(4,stepWidth*0.18),accent)}
                if m.playing && step==n {
                    box(CGRect(x:cell.minX+2,y:cell.maxY+1,width:cell.width-4,height:2),hot,1)
                }
            }
            for (n,value) in [l.length,l.count,l.shift].enumerated() {
                number(control(n,mid),.number(i,n),value)
            }
        }
    }
}
