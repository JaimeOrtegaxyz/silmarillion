import AppKit

extension Surface {
    func drawEditor(_ r:CGRect) {
        let widths=r.width<735 ? [47.0,47,49,56,53,43,47]:[55.0,55,57,63,64,50,56]
        var x=r.minX
        for (n,tab) in Editor.allCases.enumerated() {
            let area=CGRect(x:x,y:r.minY,width:widths[n],height:29)
            target(area,.tab(tab))
            if tab==editor || hover == .tab(tab) { box(area,tab==editor ? black:face,5) }
            label(tab.name,area.midX,area.midY,r.width<735 ? 12:13,tab==editor ? white:muted,true,0.5)
            if tab == .takes && selectedTake != nil && editor != tab {
                dot(CGPoint(x:area.maxX-3,y:area.minY+6),2.5,accent)
            }
            x+=widths[n]+1
        }
        if editor == .notes || editor == .shape || editor == .motion || editor == .design {
            button(CGRect(x:x+3,y:r.minY+1,width:42,height:27),.laneMenu,padKeys[selected],false,true)
            if editor == .notes && m.lanes[selected].patch.kit==nil {
                button(CGRect(x:x+50,y:r.minY+1,width:65,height:27),.upper,upper ? "9 – 16":"1 – 8",upper)
            } else if editor == .shape {
                button(CGRect(x:x+50,y:r.minY+1,width:88,height:27),.field,parameter.name,false,true)
            }
        }
        if editor == .steps || editor == .notes || editor == .shape || editor == .motion {
            let mini=r.width<780
            let pw=mini ? 23.0:27.0
            let start=r.maxX-4*pw-(mini ? 31:74)
            if r.width>832 { label("Page",start-10,r.minY+14,12,muted,false,1) }
            for j in 0...3 {
                let rect=CGRect(x:start+pw*Double(j),y:r.minY+1,width:pw-2,height:27)
                let written=m.lanes.contains { $0.length>16*j }
                target(rect,.page(j))
                if j==page || hover == .page(j) { box(rect,j==page ? wash:face,4) }
                label(String(j+1),rect.midX,rect.midY,12,j==page ? accent:written ? black:muted,true,0.5,true)
                if m.playing && m.partBar%4==j {
                    box(CGRect(x:rect.minX+6,y:rect.maxY-3,width:rect.width-12,height:2),hot,1)
                }
            }
            button(CGRect(x:start+4*pw+3,y:r.minY+1,width:mini ? 28:71,height:27),.follow,mini ? "→":"Follow",follow)
            if editor == .steps {
                let small=start-x<183
                button(CGRect(x:x+6,y:r.minY+1,width:73,height:27),.phrases,"Phrases")
                if small {button(CGRect(x:x+84,y:r.minY+1,width:38,height:27),.rowMenu,"•••")}
                else {button(CGRect(x:x+85,y:r.minY+1,width:91,height:27),.rowMenu,"Row edits",false,true)}
            }
            if editor == .shape && start-x>207 {
                button(CGRect(x:x+145,y:r.minY+1,width:52,height:27),.resetField,"Reset")
            }
        } else if editor == .design {
            button(CGRect(x:r.maxX-148,y:r.minY+1,width:148,height:27),.instrument(selected),clipped(m.name(selected),width:110,size:13),false,true)
        } else if editor == .form {
            label("\(m.totalBars) bars",r.maxX-98,r.minY+14,13,muted,false,1)
            button(CGRect(x:r.maxX-87,y:r.minY,width:87,height:28),.chain,m.chain ? "Chain on":"Chain off",m.chain)
        } else {
            button(CGRect(x:r.maxX-227,y:r.minY,width:132,height:28),.takeLength,
                   takeBars==0 ? "Recent audio":"Last \(takeBars) bar"+(takeBars==1 ? "":"s"),false,true)
            button(CGRect(x:r.maxX-88,y:r.minY,width:88,height:28),.take,"Catch   C",true)
        }
        let body=CGRect(x:r.minX,y:r.minY+35,width:r.width,height:r.height-35)
        switch editor {
        case .steps: sequencer(body)
        case .notes,.shape: detail(body)
        case .motion: curves(body)
        case .design: workshop(body)
        case .form: arrangement(body)
        case .takes: takes(body)
        }
    }
    func sequencer(_ r:CGRect) {
        let x=r.minX, y=r.minY, h=(r.height-30)/4
        let a=x+94
        let ctrlX=r.maxX-146
        let gap=r.width<690 ? 3.0:5.0
        let dx=(ctrlX-a-13-gap*3)/16
        let pos=Int(m.position), origin=m.origin
        for j in 0..<16 {
            let mid=a+dx*(Double(j)+0.5)+Double(j/4)*gap
            let focus=feel.lift*exp(-pow((Double(j)-feel.highlight)/1.15,2))
            let current=m.playing && pos%16==j
            let color:NSColor=current ? hot:focus>0.5 ? accent:j%4==0 ? black:muted
            let tick=(j%4==0 ? 5.0:2.0)+focus*4
            box(CGRect(x:mid-0.8,y:y+26-tick,width:1.6,height:tick),color)
            label(String(j+1+page*16),mid,y+11-focus*2,11,color,j%4==0 || current,0.5,true)
        }
        label("Voice",x+3,y+13,12,muted)
        for (n,text) in ["Steps","Hits","Shift"].enumerated() {
            label(text,ctrlX+22+Double(n)*51,y+13,12,muted,false,0.5)
        }
        for i in 0..<4 {
            let l=m.effective(i), v=l.voice, src=m.effective(v.source)
            let row=y+30+Double(i)*h, mid=row+h/2
            rows[i]=CGRect(x:x,y:row,width:r.width,height:h)
            let chosen=i==selected
            if chosen {
                box(CGRect(x:x-8,y:row+1,width:r.width+16,height:h-2),wash,5)
                box(CGRect(x:x-8,y:row+6,width:3,height:h-12),accent,1)
            }
            let mute=CGRect(x:x+2,y:mid-11,width:22,height:22)
            target(mute,.mute(i))
            let solo=m.solo==i
            outline(mute,solo ? accent:v.muted ? black:hover == .mute(i) ? grid:white,solo ? accent:v.muted ? black:grid,4)
            label(solo ? "S":"M",mute.midX,mid,11,solo || v.muted ? white:muted,true,0.5)
            target(CGRect(x:x+25,y:row,width:65,height:h),.select(i))
            label(clipped(m.name(i),width:l.patch.pinned ? 49:57,size:13),x+31,mid,12,chosen || hover == .select(i) ? accent:black,true)
            if l.patch.pinned { dot(CGPoint(x:x+84,y:mid),2.4,accent) }
            let step=l.index(pos,origin)
            for j in 0..<16 {
                let n=page*16+j
                let rect=CGRect(x:a+Double(j)*dx+Double(j/4)*gap,y:row,width:dx,height:h)
                let ch=min(47,h-9)
                let cell=CGRect(x:rect.minX+1.5,y:mid-ch/2,width:dx-3,height:ch)
                let action=Action.step(i,n)
                target(rect,action)
                let filled=hover==action
                if n>=l.length {
                    box(CGRect(x:rect.midX-3,y:mid,width:6,height:1.5),filled ? accent:grid)
                    if filled { box(CGRect(x:rect.midX-0.75,y:mid-3,width:1.5,height:6),accent) }
                    continue
                }
                let on=l.has(n)
                let ref=src.index(pos-step+n-v.delay,origin)
                let match=src.has(ref)
                let skip=v.rule==2 && match && on
                let answer=v.rule==1 && match && !on
                let quiet=v.muted || (m.solo != nil && !solo)
                let color=quiet ? grid:chosen ? accent:black
                let fill:NSColor=chosen ? white:n%4==0 ? NSColor(0xdfe0d9):NSColor(0xe9eae5)
                box(cell,filled ? NSColor(0xc7d1f2):fill,3)
                if on {
                    let c=l.cells[n]
                    let height=c.velocity == 0 ? cell.height:max(4,cell.height*min(1,c.velocity/1.2))
                    let width=(cell.width-Double(c.rolls-1))/Double(c.rolls)
                    for index in 0..<c.rolls {
                        let px=cell.minX+Double(index)*(width+1)
                        box(CGRect(x:px,y:cell.maxY-height,width:width,height:height),skip ? grid:filled ? color.alpha(0.65):color,min(3,width/3))
                    }
                    if skip || (v.rule==3 && match) {
                        box(CGRect(x:cell.minX+3,y:mid-1,width:cell.width-6,height:2),skip ? black:hot)
                    } else if let degree=c.note, height>=13, (cell.width>=23 || l.patch.kit != nil) && c.rolls==1 {
                        let title=l.patch.kit != nil ? noteKeys[degree%8]:m.noteName(degree,l,i)
                        label(clipped(title,width:cell.width-2,size:10),cell.midX,cell.maxY-height/2,10,quiet ? muted:white,true,0.5,true)
                        if c.stack != nil && cell.width>=15 {
                            box(CGRect(x:cell.minX+4,y:cell.maxY-4,width:cell.width-8,height:1.5),white.alpha(0.65))
                        }
                    }
                    if c.chance<1 || c.condition != 0 {
                        dot(CGPoint(x:cell.maxX-3,y:cell.maxY-3),2,hot)
                    }
                }
                if answer { dot(CGPoint(x:cell.midX,y:mid),min(4,dx*0.18),accent) }
                if m.playing && step==n {
                    box(CGRect(x:cell.minX,y:cell.maxY+1,width:cell.width,height:2.5),hot,1)
                }
            }
            for (n,value) in [l.length,l.count,l.shift].enumerated() {
                number(CGRect(x:ctrlX+Double(n)*51,y:mid-13,width:44,height:26),.number(i,n),value)
            }
        }
    }
}
