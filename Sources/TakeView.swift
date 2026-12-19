import AppKit

extension Surface:NSDraggingSource {
    func takes(_ r:CGRect) {
        let x=r.minX,w=r.width,y=r.minY
        let width=min(230,w*0.3)
        button(CGRect(x:x,y:y+6,width:width,height:28),.browseTakes,"Saved takes",false,true)
        button(CGRect(x:r.maxX-84,y:y+6,width:84,height:28),.revealTake,"Show files")
        guard let take=selectedTake else {
            label("Keep the phrase you just heard",r.midX,r.midY-13,17,black,true,0.5)
            label("Press C to catch recent bars, including the live ending.",r.midX,r.midY+16,13,muted,false,0.5)
            label("WAV and MIDI go to Music / Silmarillion / Takes.",r.midX,r.midY+39,12,muted,false,0.5)
            return
        }
        let selection=cut ?? 0..<take.frames
        let seconds=Double(selection.count)/Double(Sound.rate)
        let duration=String(format:"%.2f s",seconds)
        let tempo=take.info.constantTempo ? "\(take.info.bpm) bpm":"variable"
        label(duration+"  ·  "+tempo,x+width+14,y+20,12,muted,false,0,true)
        button(CGRect(x:r.maxX-227,y:y+6,width:62,height:28),.takeAudio,"WAV")
        button(CGRect(x:r.maxX-158,y:y+6,width:62,height:28),.takeMIDI,"MIDI")
        let wave=CGRect(x:x,y:y+44,width:w,height:r.height-94)
        target(wave,.trimTake)
        box(wave,black,5)
        let playing=takePlayer?.isPlaying == true
        let progress=playing ? (takePlayer!.currentTime/takePlayer!.duration):0
        let from=Double(selection.lowerBound)/Double(take.frames)
        let to=Double(selection.upperBound)/Double(take.frames)
        let current=from+(to-from)*progress
        let dx=w/Double(max(1,takePeaks.count))
        for (n,value) in takePeaks.enumerated() {
            let h=max(1,Double(value)*(Double(wave.height)-14))
            let t=Double(n)/Double(takePeaks.count)
            let ink:NSColor=t<from || t>to ? muted:t<current ? hot:white
            box(CGRect(x:wave.minX+dx*Double(n),y:wave.midY-h/2,width:max(1,dx-0.5),height:h),ink)
        }
        for (n,frame) in take.boundaries.dropLast().enumerated() {
            let px=x+Double(frame)*w/Double(take.frames)
            if n>0 {box(CGRect(x:px,y:wave.minY,width:1,height:wave.height),hot)}
            if take.info.bars>0 { label(String(n+1),px+7,wave.minY+10,10,white,true,0,true) }
        }
        for f in [from,to] {
            let px=x+w*f
            box(CGRect(x:px-1,y:wave.minY,width:2,height:wave.height),hot)
            box(CGRect(x:px-4,y:wave.midY-9,width:8,height:18),hot,2)
        }
        if playing {
            box(CGRect(x:x+w*current,y:wave.minY,width:1.5,height:wave.height),white)
        }
        let bottom=r.maxY-35
        button(CGRect(x:x,y:bottom,width:78,height:28),.playTake,playing ? "Stop":"Listen",playing)
        if cut != nil {
            button(CGRect(x:x+87,y:bottom,width:85,height:28),.saveCut,"Keep cut")
            label("Double-click to reset",x+182,bottom+14,11,muted)
        } else {
            label(clipped(take.info.title,width:w-399,size:12),x+91,bottom+14,12,muted)
        }
        button(CGRect(x:r.maxX-290,y:bottom,width:133,height:28),.printTake,"Print to section",false,true)
        button(CGRect(x:r.maxX-149,y:bottom,width:149,height:28),.putTake,"Sample on pad",false,true)
    }
    func editRange(_ t:Target,_ p:CGPoint,begin:Bool) {
        guard let take=selectedTake else { return }
        let frames=take.frames, width=t.rect.width
        let f=max(0,min(1,(p.x-t.rect.minX)/width))
        let pos=Int((f*Double(frames)).rounded())
        let marks=take.boundaries
        let limits=cut ?? (0..<frames)
        let snap=take.info.bars>1 && !freeTrim
        let value=snap ? marks.min(by:{abs($0-pos)<abs($1-pos)}) ?? pos:pos
        if begin {
            stopPreview()
            let tolerance=Int(10*Double(frames)/width)
            if abs(limits.lowerBound-pos)<=tolerance { dragAnchor=limits.upperBound;return }
            if abs(limits.upperBound-pos)<=tolerance { dragAnchor=limits.lowerBound;return }
            dragAnchor=value
            if snap {
                let j=max(0,min(marks.count-2,(marks.firstIndex(where:{$0>pos}) ?? marks.count-1)-1))
                cut=marks[j]..<marks[j+1]
                dragAnchor=marks[j]
            }
            return
        }
        if let a=dragAnchor,abs(a-value)>=64 {
            let new=min(a,value)..<max(a,value)
            cut=new.count==frames ? nil:new
        }
        needsDisplay=true
    }
    func dragFile(_ t:Target,_ event:NSEvent) {
        guard let take=selectedTake?.cropped(cut) else {return}
        do {
            let ext=t.action == .takeAudio ? "wav":"mid"
            let folder=storage.directory.deletingLastPathComponent().appendingPathComponent("Clips")
            let url=folder.appendingPathComponent(storage.title(take.info.bpm)+" "+UUID().uuidString.prefix(6)+"."+ext)
            try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
            let data=ext=="wav" ? take.wav:MIDI.file(events:take.info.events,bpm:take.info.bpm,frames:take.frames)
            try data.write(to:url)
            let item=NSDraggingItem(pasteboardWriter:url as NSURL)
            let image=NSWorkspace.shared.icon(forFile:url.path)
            item.setDraggingFrame(t.rect,contents:image)
            pressed=nil
            beginDraggingSession(with:[item],event:event,source:self)
        } catch { report(error) }
    }
    func draggingSession(_ session:NSDraggingSession,sourceOperationMaskFor context:NSDraggingContext)->NSDragOperation {
        .copy
    }
}
