import AppKit
import UniformTypeIdentifiers

struct Checkpoint {
    let sketch:Pattern
    let document:URL?
}

extension Surface {
    func checkpoint(_ pattern:Pattern?=nil) {
        history.append(Checkpoint(sketch:pattern ?? Pattern(m),document:fileURL))
        future.removeAll()
        // Most gestures share the same immutable samples. Evict old undo
        // records by unique audio storage, too, when loading many long clips.
        var seen=Set<ObjectIdentifier>(),bytes=0,keep=0
        for entry in history.reversed().prefix(64) {
            if let clips=entry.sketch.clips {
                for clip in clips.values where seen.insert(ObjectIdentifier(clip)).inserted {
                    bytes+=clip.samples.count*4
                }
            }
            if bytes>160*1024*1024 {break}
            keep+=1
        }
        history.removeFirst(history.count-keep)
    }
    @objc func revertEdit() {
        if browser != nil {closeBrowser(false);return}
        guard let snapshot=history.popLast() else { return }
        future.append(Checkpoint(sketch:Pattern(m),document:fileURL));resetInput()
        do { try snapshot.sketch.restore(m,restart:false);fileURL=snapshot.document;changed("Undo") }
        catch { report(error) }
    }
    @objc func redoEdit() {
        guard let snapshot=future.popLast() else { return }
        history.append(Checkpoint(sketch:Pattern(m),document:fileURL));resetInput()
        do { try snapshot.sketch.restore(m,restart:false);fileURL=snapshot.document;changed("Redo") }
        catch { report(error) }
    }
    func toggleRecording() {
        if !m.recording { checkpoint() }
        m.record()
    }
    @objc func savePattern() {
        if let url=fileURL { writeSketch(url) }
        else { savePatternAs() }
    }
    @objc func savePatternAs() {
        resetInput()
        let dialog=NSSavePanel()
        dialog.nameFieldStringValue=m.name+".json"
        dialog.allowedContentTypes=[.json]
        guard dialog.runModal() == .OK, let url=dialog.url else { return }
        writeSketch(url)
    }
    private func writeSketch(_ url:URL) {
        let previous=m.title
        do {
            m.title=String(url.deletingPathExtension().lastPathComponent.prefix(128))
            try Pattern(m).write(url)
            fileURL=url
            m.edited=false
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            changed("Saved "+url.lastPathComponent)
        } catch { m.title=previous;report(error) }
    }
    @objc func openPattern() {
        resetInput()
        let dialog=NSOpenPanel()
        dialog.allowedContentTypes=[.json]
        guard dialog.runModal() == .OK, let url=dialog.url else { return }
        openSketch(url)
    }
    @objc func previousSession() {
        resetInput()
        guard FileManager.default.fileExists(atPath:recovery.previousURL.path) else {return}
        openSketch(recovery.previousURL,example:true)
        changed("Restored the pre-upgrade sketch. ⌘S saves a new copy.")
    }
    func openJetty() {
        if let url=Bundle.main.url(forResource:"Jetty",withExtension:"json") {openSketch(url,example:true)}
        else {changed("Rebuild Silmarillion to include the Jetty example.")}
    }
    @objc func openExample() {
        guard let url=Bundle.main.url(forResource:"Copper",withExtension:"json") else {
            changed("Build Silmarillion with the bundled Copper sketch to play this example.")
            return
        }
        openSketch(url,example:true)
    }
    func openSketch(_ url:URL,example:Bool=false) {
        do {
            let pattern=try Pattern.read(url)
            let previous=Pattern(m)
            try pattern.restore(m)
            checkpoint(previous)
            // Avoid saving back over examples and older-format files.
            fileURL=(example || pattern.version<4) ? nil:url
            if url != recovery.previousURL {
                m.title=String(url.deletingPathExtension().lastPathComponent.prefix(128))
            }
            m.edited=false
            rowKeys=m.lanes.contains(where:{$0.isNative})
            page=0;selected=0;upper=false;editor = .steps;stopPreview()
            if !example { NSDocumentController.shared.noteNewRecentDocumentURL(url) }
            changed("Opened "+url.lastPathComponent)
        } catch { report(error) }
    }
}
