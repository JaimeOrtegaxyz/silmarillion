import AppKit
import AVFoundation

class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let surface = Surface(frame:NSRect(x:0,y:0,width:1180,height:724))
    var window: NSWindow!
    func applicationDidFinishLaunching(_ note: Notification) {
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle:"Quit Silmarillion",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = appMenu
        let file = NSMenu(title:"File")
        file.addItem(withTitle:"Open Sketch…",action:#selector(Surface.openPattern),keyEquivalent:"o").target = surface
        file.addItem(withTitle:"Save Pattern As…",action:#selector(Surface.savePattern),keyEquivalent:"s").target = surface
        file.addItem(NSMenuItem.separator())
        let previous=file.addItem(withTitle:"Open Pre-Upgrade Session",action:#selector(Surface.previousSession),keyEquivalent:"")
        previous.target=surface
        file.addItem(NSMenuItem.separator())
        file.addItem(withTitle:"Load Sample on Pad…",action:#selector(Surface.chooseSample),keyEquivalent:"i").target=surface
        file.addItem(withTitle:"Catch Recent Performance",action:#selector(Surface.captureRecent),keyEquivalent:"").target=surface
        file.addItem(withTitle:"Export Section…",action:#selector(Surface.exportLoop),keyEquivalent:"e").target=surface
        let chain=file.addItem(withTitle:"Export Chain…",action:#selector(Surface.exportForm),keyEquivalent:"e")
        chain.target=surface
        chain.keyEquivalentModifierMask=[.command,.shift]
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu=file
        let edit = NSMenu(title:"Edit")
        edit.addItem(withTitle:"Undo",action:#selector(Surface.revertEdit),keyEquivalent:"z").target = surface
        let redo=edit.addItem(withTitle:"Redo",action:#selector(Surface.redoEdit),keyEquivalent:"z")
        redo.target=surface
        redo.keyEquivalentModifierMask=[.command,.shift]
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu=edit
        let instrument=NSMenu(title:"Instrument")
        instrument.addItem(withTitle:"Browse Sounds…",action:#selector(Surface.chooseSound),keyEquivalent:"i").target=surface
        instrument.items.last?.keyEquivalentModifierMask=[.command,.shift]
        instrument.addItem(withTitle:"Browse Phrases…",action:#selector(Surface.choosePhrase),keyEquivalent:"y").target=surface
        instrument.addItem(NSMenuItem.separator())
        instrument.addItem(withTitle:"Blank Sketch with These Sounds",action:#selector(Surface.blankScore),keyEquivalent:"n").target=surface
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu=instrument
        let win = NSMenu(title:"Window")
        win.addItem(withTitle:"Minimize",action:#selector(NSWindow.miniaturize(_:)),keyEquivalent:"m")
        win.addItem(withTitle:"Close",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        menu.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = win
        NSApp.mainMenu = menu
        window = NSWindow(contentRect:surface.bounds,styleMask:[.titled,.closable,.resizable,.miniaturizable],
                          backing:.buffered,defer:false)
        window.title = "Silmarillion"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .visible
        window.backgroundColor = paper
        window.contentMinSize = NSSize(width:920,height:622)
        window.contentView = surface
        window.delegate = self
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(surface)
        NSApp.activate(ignoringOtherApps:true)
        surface.m.load(Pieces.first)
        do {
            if let draft=try surface.recovery.introduce(surface.m) {
                surface.checkpoint(draft)
                surface.changed("Space plays Inlet. Your previous session is in File or press ⌘Z.")
                surface.noticeUntil=surface.now+14
            }
        }
        catch { surface.changed("Couldn’t restore the previous session. Open a saved sketch with ⌘O.") }
        previous.isHidden = !FileManager.default.fileExists(atPath:surface.recovery.previousURL.path)
        surface.rowKeys=surface.m.lanes.contains(where:{$0.isNative})
        do { try surface.m.sound.start() }
        catch {
            NSAlert(error:error).runModal()
            NSApp.terminate(nil)
            return
        }
        NotificationCenter.default.addObserver(self,selector:#selector(audioDeviceChanged),
                                               name:.AVAudioEngineConfigurationChange,object:nil)
        let timer = Timer(timeInterval:1.0/45,repeats:true) { [weak self] _ in self?.surface.frameTick() }
        RunLoop.main.add(timer,forMode:.common)
    }
    @objc func audioDeviceChanged(_ note:Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            do { try self.surface.m.sound.resumeIfNeeded() }
            catch { self.surface.changed("Check audio output. "+error.localizedDescription) }
        }
    }
    func windowDidResignKey(_ notification: Notification) { surface.resetInput() }
    func applicationWillTerminate(_ notification: Notification) {
        NotificationCenter.default.removeObserver(self)
        surface.resetInput()
        surface.m.sound.stop()
        surface.recovery.update(surface.m,time:surface.now,finish:true)
        surface.takeQueue.sync {}
        surface.renderQueue.sync {}
    }
    func applicationDidBecomeActive(_ notification: Notification) {
        do { try surface.m.sound.resumeIfNeeded() }
        catch { surface.changed("Audio output unavailable. "+error.localizedDescription) }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

if CommandLine.arguments.contains("--test") {
    try selfTest()
} else if CommandLine.arguments.contains("--live-test") {
    do { try liveAudioCheck() } catch { print(error.localizedDescription);exit(1) }
} else if CommandLine.arguments.contains("--layout-test") {
    _ = NSApplication.shared
    try checkLayouts()
} else if CommandLine.arguments.contains("--preview") {
    _ = NSApplication.shared
    try preview()
} else {
    let application = NSApplication.shared
    application.setActivationPolicy(.regular)
    application.appearance = NSAppearance(named:.aqua)
    let delegate = App()
    application.delegate = delegate
    application.run()
}
