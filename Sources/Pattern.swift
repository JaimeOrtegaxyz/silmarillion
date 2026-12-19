import AppKit
import UniformTypeIdentifiers

struct Pattern: Codable {
    let version, preset, bpm, root: Int
    let title:String?
    let room, volume, scatter: Double
    let lanes: [Lane]
    let sections: [[Lane]]?
    let section, scale: Int?
    let axes: [Axis]?
    let chain: Bool?
    let groove: Groove?
    let clips: [Int:AudioClip]?

    init(_ m: Machine) {
        title=m.title
        sections=m.bank; section=m.section; scale=m.scale; axes=m.axes; chain=m.chain
        version=4; preset=m.preset; bpm=m.bpm; root=m.root
        room=m.room; volume=m.volume; scatter=m.scatter; lanes=m.lanes
        groove=m.groove; clips=m.clips
    }
    func restore(_ m:Machine,restart:Bool=true) throws {
        guard (1...4).contains(version), Machine.presets.indices.contains(preset),
              (40...240).contains(bpm), (0...7).contains(root),
              [room,volume,scatter].allSatisfy({ (0...1).contains($0) }),
              (0...3).contains(section ?? 0), Machine.scales.indices.contains(scale ?? 0),
              Set(axes ?? [.tone,.density]).count==2, (axes?.count ?? 2)==2,
              (sections?.count ?? 4)==4, ((sections ?? [])+[lanes]).allSatisfy({ group in
                  group.count==4 && group.allSatisfy { $0.valid }
              }), groove?.valid ?? true,
              clips?.keys.allSatisfy({ (0...3).contains($0) }) ?? true else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let bank=sections ?? Machine.sections(lanes)
        for group in bank {
            for (i,lane) in group.enumerated() where lane.patch.sound == .sample && clips?[i] == nil {
                throw MusicError.message("Missing embedded audio on pad \(i+1).")
            }
        }
        let old=m.clips
        do { for i in 0..<4 { try m.install(clips?[i],at:i) } }
        catch {
            for i in 0..<4 { try? m.install(old[i],at:i) }
            throw error
        }
        m.releaseAll()
        if restart { m.sound.send(.hush,0); m.sound.send(.transport,0,Double(bpm),scatter) }
        m.recording=false; m.solo=nil; m.section=section ?? 0; m.queued=nil
        m.title=title.map { String($0.prefix(128)) };m.preset=preset; m.bank=bank; m.scale=scale ?? 0
        m.axes=axes ?? [.tone,.density]; m.chain=chain ?? false
        m.bpm=bpm; m.root=root; m.room=room; m.volume=volume; m.scatter=scatter
        m.groove=groove ?? Groove()
        m.edited=true
        m.syncBank()
        m.mix()
    }
    func write(_ url:URL) throws {
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        try encoder.encode(self).write(to:url,options:.atomic)
    }
    static func read(_ url:URL) throws -> Pattern {
        let size=try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0
        guard size<90_000_000 else { throw MusicError.message("File too large for a Silmarillion sketch.") }
        return try JSONDecoder().decode(Pattern.self,from:Data(contentsOf:url))
    }
}

final class Recovery {
    private let queue=DispatchQueue(label:"Silmarillion.Recovery",qos:.utility)
    private var savedRevision = -1
    private var savedTime = 0.0
    private var writing=false, disabled=false
    let url:URL
    var previousURL:URL {url.deletingLastPathComponent().appendingPathComponent("Before Silmarillion 2.json")}
    init(folder:URL?=nil) {
        let directory=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
        url=(folder ?? directory.appendingPathComponent("Silmarillion")).appendingPathComponent("Last session.json")
    }
    // On the first upgrade keep the exact previous draft, including embedded
    // clips. Do not autosave the introductory piece just because it opened.
    func introduce(_ m:Machine)throws->Pattern? {
        guard FileManager.default.fileExists(atPath:url.path) else {return nil}
        let version=try recover(m)
        guard version<4 && !FileManager.default.fileExists(atPath:previousURL.path) else {return nil}
        do {try FileManager.default.copyItem(at:url,to:previousURL)}
        catch {return nil}
        let draft=Pattern(m)
        m.load(Pieces.first)
        savedRevision=m.revision
        return draft
    }
    @discardableResult func recover(_ m:Machine) throws ->Int {
        guard FileManager.default.fileExists(atPath:url.path) else { return 4 }
        do {
            let original=try Pattern.read(url)
            try original.restore(m)
            savedRevision=m.revision
            return original.version
        } catch {
            // Keep unreadable recovery data intact before creating a new draft.
            let backup=url.deletingLastPathComponent().appendingPathComponent("Recovered-"+UUID().uuidString+".json")
            do { try FileManager.default.copyItem(at:url,to:backup) }
            catch { disabled=true }
            throw error
        }
    }
    func update(_ m:Machine,time:Double,finish:Bool=false) {
        guard !disabled else {return}
        if finish { queue.sync {} }
        guard m.revision != savedRevision, finish || (!writing && time-savedTime>12) else { return }
        let snapshot=Pattern(m), destination=url
        let revision=m.revision
        savedTime=time; writing=true
        let store={
            do {
                try FileManager.default.createDirectory(at:destination.deletingLastPathComponent(),withIntermediateDirectories:true)
                try snapshot.write(destination)
                return true
            } catch {
                NSLog("Silmarillion session recovery: %@",error.localizedDescription)
                return false
            }
        }
        if finish { _=store() }
        else {
            queue.async {
                let ok=store()
                DispatchQueue.main.async {
                    self.writing=false
                    if ok { self.savedRevision=revision }
                }
            }
        }
    }
}

