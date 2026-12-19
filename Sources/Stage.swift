import AppKit

extension Surface {
    func toggleGlobalMode(_ mode:Int) {
        checkpoint()
        m.releaseAll()
        if mode==2 { widePad=false }
        if m.groove.playMode==mode { m.groove.playMode=0 }
        else { m.groove.playMode=mode }
        m.edited=true
        needsDisplay=true
    }
    @objc func toggleStage() {
        onStage.toggle()
        pressed=nil
        hover=nil
        if onStage { stopPreview() }
        needsDisplay=true
    }
    func toggleWide() {
        if !widePad && m.groove.playMode==2 { toggleGlobalMode(2) }
        widePad.toggle()
        changed(widePad ? "Full trackpad on "+padKeys[selected]+"   ·   Q W E R selects a pad":"Four trackpad zones")
    }
    func stage(_ margin:Double,_ time:Double) {
        let w=bounds.width,h=bounds.height
        let gap=12.0, width=(w-2*margin-3*gap)/4
        let y=Layout.header+margin, height=floor((h-215)*0.66)
        let pos=Int(m.position)
        for i in 0..<4 {
            let r=CGRect(x:margin+Double(i)*(width+gap),y:y,width:width,height:height).aligned
            drawPad(i,r,time)
            let lane=m.effective(i)
            let step=lane.index(pos,m.origin)
            let page=step/16
            let strip=CGRect(x:r.minX,y:r.maxY+10,width:r.width,height:13)
            for j in 0..<16 {
                let n=16*page+j
                let on=n<lane.length && lane.has(n)
                let active=m.playing && step==n
                let ink=active ? hot:on && !lane.voice.muted ? (selected==i ? accent:black):grid
                let cell=strip.column(j,of:16,gap:2).height(n<lane.length ? 13:2)
                box(cell,ink,1)
            }
            let caption=m.solo==i ? "Solo":lane.voice.muted ? "Muted":"\(lane.count) / \(lane.length)"
            label(caption,r.minX,r.maxY+38,12,muted,false,0,true)
            if widePad && i==selected { label("Full width",r.maxX,r.maxY+38,12,accent,true,1) }
            else if let gesture=m.gestures.values.first(where:{ $0.lane==i }) {
                let text=String(format:"%.0f  /  %.0f",gesture.x*100,gesture.y*100)
                label(text,r.maxX,r.maxY+38,12,accent,false,1,true)
            }
        }
        let top=y+height+60
        let area=CGRect(x:margin,y:top,width:w-margin*2,height:h-top-109)
        historyDisplay(area)
        let bottom=h-87
        button(CGRect(x:margin,y:bottom,width:91,height:30),.focus,"Editor",key:.tab)
        button(CGRect(x:margin+99,y:bottom,width:112,height:30),.wide,"Full width",widePad,key:.letter("U"))
        let cx=w/2-174
        segmented(CGRect(x:cx,y:bottom,width:254,height:30),Machine.modes,m.mode(selected)) { .mode($0) }
        button(CGRect(x:cx+264,y:bottom,width:93,height:30),.blendTarget,"To "+sections[m.blendSection],false,true)
        button(CGRect(x:w-margin-182,y:bottom,width:82,height:30),.commit,"Keep",key:.letter("V"))
        button(CGRect(x:w-margin-92,y:bottom,width:92,height:30),.freeze,"Repeat",m.repeating,key:.shift)
        if now<noticeUntil || track {
            label(clipped(now<noticeUntil ? notice:hint(),width:w-260,size:12),margin,h-25,12,muted)
        } else {
            shortcutLegend([(.letter("T"),"Trackpad"),(.letter("L"),"Link"),(.letter("B"),"Blend"),
                            (.letter("Z"),"Mute"),(.letter("X"),"Solo")],margin,h-25)
        }
        shortcutLegend([(.letter("C"),"Catch"),(.letter("Esc"),"Release")],w-margin-162,h-25)
    }
    private func historyDisplay(_ r:CGRect) {
        box(r,black,7)
        let left=r.minX+46,w=r.width-60
        let span=Double(Sound.rate)*480/Double(m.bpm)
        let frame=Double(synthFrame(m.sound.core))
        let height=(r.height-24)/5
        let events=Event.read(m.sound.core,limit:1024)
        for k in 0...4 {
            let y=r.minY+12+height*(Double(k)+0.5)
            label(k==4 ? "Keys":padKeys[k],left-12,y,11,k==selected ? NSColor(0x93aeff):white,false,1,true)
            box(CGRect(x:left,y:y,width:w,height:1),NSColor(0x42433f))
        }
        for e in events {
            let f=1-(frame-Double(e.frame))/span
            guard f>=0 && f<=1 else { continue }
            let x=left+w*f
            if e.kind == .bar {
                box(CGRect(x:x,y:r.minY+6,width:1,height:r.height-12),NSColor(0x82837e))
            }
            guard e.isHit else { continue }
            let y=r.minY+12+height*(Double(e.row)+0.5)
            let intensity=Double(e.velocity)
            let size=min(height-1,max(2,intensity*height*0.76))
            let color=e.row==selected ? NSColor(0x9cb3ff):white
            box(CGRect(x:x-1,y:y-size/2,width:max(2,Double(e.decay)*11),height:size),color,1)
        }
        box(CGRect(x:left+w,y:r.minY+8,width:1.5,height:r.height-16),hot)
    }
}
