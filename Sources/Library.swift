import AppKit
import AVFoundation
import UniformTypeIdentifiers

struct Library {
    let directory:URL
    var files:[URL]=[]
    init() {
        let music=FileManager.default.urls(for:.musicDirectory,in:.userDomainMask)[0]
        directory=music.appendingPathComponent("Silmarillion/Takes")
    }
    mutating func refresh() {
        let list=(try? FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)) ?? []
        files=list.filter { FileManager.default.fileExists(atPath:$0.appendingPathComponent("Events.json").path) }
            .sorted { $0.lastPathComponent>$1.lastPathComponent }
    }
    func title(_ bpm:Int) -> String {
        let f=DateFormatter()
        f.locale=Locale(identifier:"en_US_POSIX"); f.dateFormat="yyyy-MM-dd HH.mm.ss"
        return f.string(from:Date())+" · "+String(bpm)+" bpm"
    }
}

extension Surface {
    func show(_ take:Take,url:URL?) {
        stopPreview()
        cut=nil; dragAnchor=nil
        selectedTake=take
        takeURL=url
        let n=512
        takePeaks=(0..<n).map { j in
            let a=j*take.samples.count/n, b=(j+1)*take.samples.count/n
            return take.samples[a..<b].reduce(0) { max($0,abs($1)) }
        }
        let scale=max(0.001,takePeaks.max() ?? 1)
        takePeaks=takePeaks.map { $0/scale }
        needsDisplay=true
    }
    func browse() {
        storage.refresh()
        if let url=storage.files.first, selectedTake == nil {
            do { show(try Take.read(from:url),url:url) } catch { report(error) }
        }
    }
    @objc func captureRecent() {
        guard !writingTake else { return }
        do {
            let take=try Take.catchRecent(m,bars:takeBars,title:storage.title(m.bpm))
            writeTake(take)
        } catch { changed(error.localizedDescription) }
    }
    func writeTake(_ take:Take) {
            show(take,url:nil)
            writingTake=true
            let base=storage.directory
            changed("Catching "+take.info.summary)
            takeQueue.async {
                do {
                    let url=try makeFolder(at:base,name:take.info.title) { try take.save(in:$0) }
                    DispatchQueue.main.async {
                        if self.selectedTake?.info.created == take.info.created { self.takeURL=url }
                        self.writingTake=false
                        self.storage.refresh()
                        self.changed("Caught "+take.info.summary+"   ·   Open Takes to listen, print or resample")
                    }
                } catch {
                    DispatchQueue.main.async {
                        self.writingTake=false
                        self.report(error)
                    }
                }
            }
    }
    func stopPreview() {
        takePlayer?.stop()
        takePlayer=nil
    }
    func listen() {
        if takePlayer?.isPlaying == true { stopPreview(); return }
        guard let take=selectedTake?.cropped(cut) else { return }
        if m.playing { m.play() }
        resetInput()
        do {
            let player=try AVAudioPlayer(data:take.wav,fileTypeHint:AVFileType.wav.rawValue)
            player.numberOfLoops = -1
            guard player.play() else { throw MusicError.message("Couldn’t start preview playback.") }
            takePlayer=player
        } catch { report(error) }
    }
    func printSelected(_ section:Int) {
        guard let take=selectedTake?.cropped(cut) else { return }
        guard take.info.constantTempo && take.info.events.contains(where:{$0.kind == .strike}) else {
            changed("Use Sample on pad for a free chord or a tempo change.")
            return
        }
        let printed=take.printRows(from:m.lanes,swing:m.groove.swing)
        for i in 0..<4 where printed[i].patch.sound == .sample && m.clips[i]==nil {
            changed("This take used a missing clip. Sample its audio instead.")
            return
        }
        guard printed.contains(where:{$0.count>0}) else { changed("No pad hits in the last four bars.");return }
        checkpoint();stopPreview()
        m.bank[section]=printed
        m.shiftPart(section,m.degreeShift(m.section))
        m.groove.bars[section]=0
        for i in 0..<4 { m.sound.sendLane(printed[i],section*4+i) }
        m.bpm=take.info.bpm; m.tempo()
        m.syncForm();m.launch(section)
        m.edited=true
        editor = .steps;page=0
        changed("Printed pad notes into "+sections[section]+"   ·   ⌘Z to undo")
    }
    func resample(_ row:Int) {
        guard let take=selectedTake?.cropped(cut) else { return }
        do {
            let clip=try take.clip()
            stopPreview(); checkpoint()
            try m.use(clip,on:row)
            let steps=max(1,min(64,Int((take.info.seconds*Double(m.bpm)/15).rounded())))
            m.edit(row) { lane in
                lane.clear()
                lane.voice.rule=0
                lane.voice.muted=false
                lane.length=steps
                lane.set(0,true)
                lane.cells[0].note=0
                lane.cells[0].tone=1
            }
            selected=row;page=0;editor = .steps;inspectorTab=0
            changed("Take on "+padKeys[row]+"   ·   Choose slices to play it in pieces")
        } catch { report(error) }
    }
    @objc func chooseSample() {
        resetInput()
        let dialog=NSOpenPanel()
        dialog.allowedContentTypes=[.audio]
        dialog.prompt="Load on "+padKeys[selected]
        if dialog.runModal() == .OK, let url=dialog.url { loadSample(url,row:selected) }
    }
    func loadSample(_ url:URL,row:Int) {
        do {
            let clip=try AudioClip(url:url)
            checkpoint()
            try m.use(clip,on:row)
            selected=row;inspectorTab=0
            changed(clip.name+" on "+padKeys[row]+"   ·   All sections share the pad’s sample")
        } catch { report(error) }
    }
    func droppedURL(_ sender:NSDraggingInfo) -> URL? {
        let urls=sender.draggingPasteboard.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true])
        return urls?.first as? URL
    }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation { draggingUpdated(sender) }
    override func draggingUpdated(_ sender:NSDraggingInfo)->NSDragOperation {
        guard let url=droppedURL(sender),!help else { return [] }
        if url.pathExtension.lowercased()=="json" { return .copy }
        let p=convert(sender.draggingLocation,from:nil)
        dropPad=padFrames.firstIndex(where:{ $0.contains(p) })
        needsDisplay=true
        return dropPad==nil ? []:.copy
    }
    override func draggingExited(_ sender:NSDraggingInfo?) { dropPad=nil;needsDisplay=true }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
        defer { dropPad=nil;needsDisplay=true }
        guard let url=droppedURL(sender) else { return false }
        if url.pathExtension.lowercased()=="json" { openSketch(url);return true }
        guard let i=dropPad else { return false }
        loadSample(url,row:i)
        return true
    }

    @objc func exportLoop() { export(bars:m.bars(m.section),form:false) }
    @objc func exportForm() { export(bars:m.totalBars,form:true) }
    func export(bars:Int,form:Bool) {
        guard !exporting else { return }
        resetInput()
        let work=Bounce(pattern:Pattern(m),bars:bars,arrangement:form)
        let label=form ? "Chain":sections[m.section]
        let name=String(m.name.prefix(40)).replacingOccurrences(of:"/",with:"-")+" "+label+" "+String(m.bpm)+" bpm"
        let dialog=NSOpenPanel()
        dialog.canChooseFiles=false;dialog.canChooseDirectories=true;dialog.canCreateDirectories=true
        dialog.prompt="Export"
        dialog.message="Create a folder with the mix, stems, MIDI and sketch for \(bars) bar"+(bars==1 ? "":"s")+"."
        guard dialog.runModal() == .OK,let base=dialog.url else { return }
        exporting=true;exportProgress=0;needsDisplay=true
        renderQueue.async {
            do {
                var last=0.0
                let url=try makeFolder(at:base,name:name) { folder in
                    try work.render(into:folder) { f in
                        if f-last>0.025 {
                            last=f
                            DispatchQueue.main.async { self.exportProgress=f;self.needsDisplay=true }
                        }
                    }
                }
                DispatchQueue.main.async {
                    self.exporting=false
                    self.changed("Exported "+url.lastPathComponent)
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                }
            } catch {
                DispatchQueue.main.async { self.exporting=false; self.report(error) }
            }
        }
    }
}
