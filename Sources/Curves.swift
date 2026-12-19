import AppKit

extension Surface {
    func curves(_ r:CGRect) {
        let lane=m.effective(selected),axis=motionAxis
        guard lane.isNative else {
            label("Motion is available on new voices and kits.",r.midX,r.midY-22,14,black,true,0.5)
            button(CGRect(x:r.midX-77,y:r.midY+2,width:154,height:30),.instrument(selected),"Browse sounds",true)
            return
        }
        segmented(CGRect(x:r.minX,y:r.minY+1,width:min(354,r.width*0.56),height:27),
                  Motion.allCases.map(\.name),axis.rawValue) { .curve($0) }
        button(CGRect(x:r.maxX-61,y:r.minY+1,width:61,height:27),.resetCurve,"Clear")
        let points=lane.motion?[axis.rawValue] ?? [:], values=lane.curve(axis)
        let top=r.minY+54,h=r.height-62
        let left=r.minX+42,dx=(r.width-42)/16
        let level=axis == .level
        let titles=level ? ["100","50","0"]:axis == .pan ? ["R","C","L"]:["+100","0","−100"]
        func y(_ value:Double)->Double {top+h*(level ? value:(1-value)/2)}
        let x0=left+dx*0.5
        let step=lane.index(Int(m.position),m.origin)
        for i in 0...2 {
            let cy=top+Double(i)*h/2
            label(titles[i],left-9,cy,11,muted,false,1,true)
        }
        for j in 0..<16 {
            let i=page*16+j
            let area=CGRect(x:left+Double(j)*dx,y:top,width:dx-1,height:h)
            let a=Action.motionPoint(i)
            let active=m.playing && step==i
            let focus=a==hover || (pressed != nil && hotCell==i)
            label(String(i+1),area.midX,top-12,11,active ? hot:focus ? accent:muted,i%4==0,0.5,true)
            if i>=lane.length { box(area,face.alpha(0.56)); continue }
            target(area,a)
            box(area,focus ? wash:i%4==0 ? face:white)
            if lane.has(i) {box(CGRect(x:area.minX+3,y:area.maxY-4,width:area.width-6,height:3),muted.alpha(0.29),1)}
        }
        let end=min(16,lane.length-page*16)
        guard end>0 else {return}
        let lineRight=left+Double(end)*dx
        box(CGRect(x:left,y:y(0),width:lineRight-left,height:1),grid)
        let path=NSBezierPath()
        for j in -1...end {
            let i=(page*16+j+lane.length)%lane.length
            let p=CGPoint(x:x0+dx*Double(j),y:y(values[i]))
            if j == -1 {path.move(to:p)} else {path.line(to:p)}
        }
        NSGraphicsContext.saveGraphicsState()
        CGRect(x:left,y:top-6,width:lineRight-left,height:h+12).clip()
        path.lineWidth=1.65;path.lineJoinStyle = .round
        (points.isEmpty ? grid:accent).setStroke();path.stroke()
        NSGraphicsContext.restoreGraphicsState()
        for j in 0..<end {
            let i=page*16+j
            let p=CGPoint(x:x0+Double(j)*dx,y:y(values[i]))
            let hotPoint=hover == .motionPoint(i) || (pressed != nil && hotCell==i)
            if points[i] != nil {
                dot(p,hotPoint ? 5.5:4.2,accent)
                dot(p,hotPoint ? 2.4:1.8,white)
            }
            if hotPoint {
                let readout=Int(((level ? 1-values[i]:values[i])*100).rounded())
                label(String(readout),r.maxX-82,r.minY+15,13,accent,true,1,true)
                if let pointer=feel.pointer,points[i]==nil {
                    dot(CGPoint(x:p.x,y:max(top,min(top+h,pointer.y))),3,accent)
                }
            }
        }
        if m.playing && step/16==page {
            let phase=m.position.truncatingRemainder(dividingBy:1)
            let x=min(lineRight,x0+(Double(step%16)+phase)*dx)
            let value=values[step]+(values[(step+1)%lane.length]-values[step])*phase
            box(CGRect(x:x-0.7,y:top,width:1.4,height:h),hot.alpha(0.73))
            dot(CGPoint(x:x,y:y(value)),4,hot)
        }
    }
    func curveDrag(_ p:CGPoint) {
        guard let cell=targets.first(where:{ t in
            if case .motionPoint=t.action {return p.x>=t.rect.minX && p.x<t.rect.maxX+1}
            return false
        }),case .motionPoint(let n)=cell.action else {return}
        let f=min(1,max(0,(p.y-cell.rect.minY)/cell.rect.height))
        var value=motionAxis == .level ? f:1-2*f
        if abs(value)<0.035 {value=0}
        let previous=hotCell ?? n,start=lastFraction ?? value,axis=motionAxis
        m.edit(selected) { l in
            for j in min(previous,n)...max(previous,n) {
                let u=previous==n ? 1:Double(j-previous)/Double(n-previous)
                l.point(axis,j,erasing ? nil:start+(value-start)*u)
            }
        }
        hotCell=n;lastFraction=value
    }
    func changeStack(_ n:Int,_ pitch:Int) {
        var full=false
        m.edit(selected) { lane in
            lane.length=max(lane.length,n+1)
            var chord=lane.has(n) ? lane.cells[n].degrees:[]
            if chord.isEmpty && lane.has(n) {chord=[lane.patch.kit==nil ? m.root:0]}
            if chord.contains(pitch) { chord.removeAll { $0==pitch } }
            else if chord.count==4 {full=true;return}
            else { chord.append(pitch) }
            lane.set(n,!chord.isEmpty)
            lane.cells[n].setNotes(chord)
        }
        if full {changed("Up to four notes per step. Remove one to make space.")}
        else if m.lanes[selected].has(n) && !m.playing {m.audition(selected,n)}
    }
    func stretch(_ n:Int,_ p:CGPoint) {
        guard let t=targets.first(where:{$0.action == .pitch(n)}) else {return}
        let length=max(0.125,min(64,((p.x-t.rect.minX)/t.rect.width*4).rounded()/4))
        m.edit(selected) { $0.cells[n].gate=length }
        changed("Gate   "+Dial.beats(length)+" steps")
    }
}
