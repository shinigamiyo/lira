import Cocoa
import AVFoundation
import SwiftUI
import Carbon

final class Meter: ObservableObject {
    @Published var text = ""
    @Published var bars = Array(repeating:CGFloat(3),count:25)
    @Published var seconds = 0
    var stop: ()->Void = {}
    var cancel: ()->Void = {}
}
func focused() -> AXUIElement? {
    var ref:CFTypeRef?
    guard AXUIElementCopyAttributeValue(AXUIElementCreateSystemWide(),kAXFocusedUIElementAttribute as CFString,&ref) == .success, let ref, CFGetTypeID(ref)==AXUIElementGetTypeID() else{return nil}
    return (ref as! AXUIElement)
}
func secure(_ field:AXUIElement)->Bool {
    var value:CFTypeRef?
    AXUIElementCopyAttributeValue(field,kAXSubroleAttribute as CFString,&value)
    return value as? String == kAXSecureTextFieldSubrole
}
@MainActor final class App: NSObject, NSApplicationDelegate,NSMenuDelegate {
    let meter=Meter()
    let panel=NSPanel(contentRect:NSMakeRect(0,0,350,90),styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
    let status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    var recorder:AVAudioEngine?
    var speech:Speech?
    var destination:Destination?
    var timer:Timer?
    let prefs=Preferences()
    var settingsWindow:NSWindow?
    var last="" { didSet {prefs.hasLast = !last.isEmpty; prefs.lastMessage=""} }
    var ready:Bool {prefs.modelLoaded}
    var busy=false
    var hide:DispatchWorkItem?
    var micKey:EventHotKeyRef?, fallback:EventHotKeyRef?
    var activationObserver:NSObjectProtocol?
    var lastExternalPID:pid_t?
    func applicationDidFinishLaunching(_ notification:Notification){
        prefs.onTheme = { [weak self] theme in
            self?.panel.appearance = theme.appearance
            self?.settingsWindow?.appearance = theme.appearance
        }
        panel.appearance=prefs.windowTheme.appearance
        panel.isOpaque=false
        panel.backgroundColor = .clear
        panel.hasShadow=false
        panel.level = .statusBar
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        panel.contentView=NSHostingView(rootView:VoicePill(meter:meter,prefs:prefs).frame(width:350,height:90))
        if let active=NSWorkspace.shared.frontmostApplication,active.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastExternalPID=active.processIdentifier
        }
        meter.stop={[weak self] in self?.toggle()}
        meter.cancel={[weak self] in self?.finish(false)}
        activationObserver=NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.didActivateApplicationNotification,object:nil,queue:.main){[weak self] note in
            MainActor.assumeIsolated {
                guard let self,let active=note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else{return}
                let ownPID=ProcessInfo.processInfo.processIdentifier
                guard active.processIdentifier != ownPID else{return}
                self.lastExternalPID=active.processIdentifier
                if let target=self.destination?.pid,active.processIdentifier != target {self.destination?.changed=true}
            }
        }
        let face=art("Face")
        face.size=NSSize(width:15,height:16)
        face.isTemplate=true
        face.accessibilityDescription="Lira"
        status.button?.image=face
        status.button?.setAccessibilityLabel("Lira")
        status.button?.toolTip="Lira · Диктовка"
        let menu=NSMenu()
        menu.delegate=self
        status.menu=menu
        var type=EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(),{_,_,_ in
            DispatchQueue.main.async{app.toggle()}
            return noErr
        },1,&type,nil,nil)
        prefs.refresh()
        prefs.onSwitch={ [weak self] value in
            self?.prefs.enabled=value
            UserDefaults.standard.set(!value,forKey:"disableMic")
            self?.syncKeys()
        }
        prefs.onShortcut={ [weak self] chord in self?.chooseChord(chord) }
        prefs.onAccess={ [weak self] index in self?.request(index) }
        prefs.onCopy={ [weak self] in self?.copyLast() }
        prefs.onClear={ [weak self] in self?.last="";self?.prefs.lastMessage="Фраза удалена из памяти Lira" }
        chooseChord(prefs.chord)
        syncKeys()
        Timer.scheduledTimer(withTimeInterval:3,repeats:true){ [weak self] _ in
            MainActor.assumeIsolated {
                self?.syncKeys()
                if self?.settingsWindow?.isVisible==true {self?.prefs.refresh()}
            }
        }
        let models = prefs.models
        models.canSwap = { [weak self] in self?.recorder == nil && self?.busy == false }
        models.stateChanged = { [weak self,weak models] in
            guard let self,let models else {return}
            self.prefs.modelLoaded=models.ready
            self.prefs.modelError=models.current == nil && models.pending == nil
            guard models.pending == nil else {return}
            self.prefs.refresh()
            if !models.ready {self.prefs.page = .engine}
            if models.failed && models.ready {return}
            if self.recorder == nil && !self.busy {
                self.show(models.ready ? (self.prefs.permitsInput ? "Готова к диктовке" : "Проверьте разрешения Lira") : "Выберите модель в настройках")
            }
        }
        models.start()
        if !CommandLine.arguments.contains("--quiet") {showPreferences()}
    }
    func chooseChord(_ chord:Chord) {
        if chord==prefs.chord && fallback != nil {prefs.shortcutError="";return}
        var next:EventHotKeyRef?
        let result=RegisterEventHotKey(chord.code,UInt32(controlKey|optionKey),
            EventHotKeyID(signature:1234,id:chord.code+100),GetApplicationEventTarget(),0,&next)
        guard result==noErr,let next else {
            prefs.shortcutError="Сочетание занято. Выберите другое или запустите диктовку через меню."
            return
        }
        if let old=fallback {UnregisterEventHotKey(old)}
        fallback=next
        prefs.chord=chord
        prefs.keyAvailable=true
        prefs.shortcutError=""
        UserDefaults.standard.set(chord.rawValue,forKey:"chord")
    }
    func syncKeys(){
        if prefs.enabled {
            if micKey==nil {RegisterEventHotKey(UInt32(kVK_F18),0,EventHotKeyID(signature:1234,id:1),GetApplicationEventTarget(),0,&micKey)}
            if micKey != nil && AXIsProcessTrusted(){_ = bindMic(1)}
        } else {
            if AXIsProcessTrusted(){_ = bindMic(0)}
            if let key=micKey {UnregisterEventHotKey(key);micKey=nil}
        }
        if prefs.micKeyRegistered != (micKey != nil) {prefs.micKeyRegistered=micKey != nil}
    }
    func menuNeedsUpdate(_ menu:NSMenu){
        prefs.refresh()
        menu.removeAllItems()
        @discardableResult
        func add(_ title:String,_ symbol:String,_ action:Selector?,_ key:String="") -> NSMenuItem {
            let item=menu.addItem(withTitle:title,action:action,keyEquivalent:key)
            item.target=self
            item.image=NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
            return item
        }
        if busy {add("Завершаю диктовку…","waveform",nil)}
        else if recorder != nil {
            add("Завершить диктовку","checkmark.circle",#selector(toggle))
            add("Отменить остаток","xmark.circle",#selector(cancel))
        } else if ready {
            let item=add("Начать диктовку","mic",#selector(toggle))
            if fallback != nil {
                item.keyEquivalent=prefs.chord == .space ? " " : prefs.chord.rawValue.lowercased()
                item.keyEquivalentModifierMask=[.control,.option]
            }
        } else {add(prefs.modelError ? "Нет модели" : "Загружаю модель…","cpu",nil)}
        if !last.isEmpty {add("Скопировать последний текст","doc.on.doc",#selector(copyLast))}
        menu.addItem(.separator())
        if recorder == nil && !busy {
            if prefs.missing > 0 {add("Проверить разрешения…","lock.shield",#selector(showAccess))}
            let modelName = prefs.models.current?.name ?? "Выбрать модель…"
            add(modelName,"cpu",#selector(showModels))
            add("Настройки…","gearshape",#selector(showPreferences),",")
        }
        add("Завершить Lira","power",#selector(quit),"q")
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        showPreferences()
        return false
    }
    @objc func showModels(){prefs.page = .engine;showPreferences()}
    @objc func showAccess(){prefs.page = .access;showPreferences()}
    @objc func showPreferences(){
        guard recorder == nil && !busy else{return}
        prefs.refresh()
        prefs.models.refresh()
        if settingsWindow == nil {
            let window=SettingsWindow(contentRect:NSMakeRect(0,0,700,510),
                styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView], backing:.buffered,defer:false)
            window.appearance=prefs.windowTheme.appearance
            window.title="Настройки Lira"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent=true
            window.titlebarSeparatorStyle = .none
            window.isMovableByWindowBackground=true
            window.isReleasedWhenClosed=false
            window.collectionBehavior = [.moveToActiveSpace,.fullScreenAuxiliary]
            let host = NSHostingView(rootView:PreferencesView(prefs:prefs))
            host.safeAreaRegions = []
            host.sizingOptions = []
            window.contentView=host
            window.center()
            window.setFrameAutosaveName("LiraPreferences")
            var frame = window.frame
            let top = frame.maxY
            frame.size = NSSize(width:700,height:510)
            frame.origin.y = top-frame.height
            window.setFrame(frame,display:false)
            settingsWindow=window
        }
        NSApp.activate()
        if settingsWindow?.isMiniaturized == true {settingsWindow?.deminiaturize(nil)}
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    func applicationDidBecomeActive(_ notification:Notification){prefs.refresh();syncKeys()}
    func request(_ index:Int){
        prefs.refresh()
        func openPrivacy(_ page:String) {
            if let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_"+page) {
                NSWorkspace.shared.open(url)
            }
        }
        if index==0 {
            if prefs.mic == .notDetermined {
                AVCaptureDevice.requestAccess(for:.audio){[weak self] _ in DispatchQueue.main.async {self?.prefs.refresh()}}
            } else {openPrivacy("Microphone")}
        } else if index==1 {
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt":true] as CFDictionary)
            openPrivacy("Accessibility")
        } else if !CGRequestPostEventAccess() {openPrivacy("Accessibility")}
        prefs.refresh()
    }
    @objc func quit(){NSApp.terminate(nil)}
    @objc func cancel(){finish(false)}
    @objc func copyLast(){
        guard !last.isEmpty else{return}
        NSPasteboard.general.clearContents()
        let ok=NSPasteboard.general.setString(last,forType:.string)
        prefs.lastMessage=ok ? "Текст скопирован" : "Не удалось скопировать"
        if recorder==nil && !busy && settingsWindow?.isKeyWindow != true {show(prefs.lastMessage)}
    }
    func typeLive(_ text:String,_ dest:Destination) {
        guard !text.isEmpty,dest.failure==nil else{return}
        guard CGPreflightPostEventAccess() else {
            dest.failure="Проверьте доступ в настройках Lira"
            return
        }
        guard let pid=dest.pid,!dest.changed,dest.sameWindow(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier==pid else {
            dest.failure="Окно изменилось · текст в меню"
            return
        }
        let focus=focused()
        guard !IsSecureEventInputEnabled(),!(focus.map(secureFocus) ?? false) else {
            dest.failure="Защищённое поле · ввод остановлен"
            return
        }
        if let field=focus.flatMap({focusedInput($0,pid)}) {
            if let original=dest.input,!CFEqual(original,field) {
                dest.failure="Поле изменилось · текст в меню"
                return
            }
            dest.input=field
            if let range=selection(field) {
                if let expected=dest.expectedCaret, Date().timeIntervalSince(dest.lastInput)>0.25, expected != range.location || range.length != 0 {
                    dest.failure="Курсор сместился · текст в меню"
                    return
                }
                dest.expectedCaret=max(range.location,dest.expectedCaret ?? 0)+text.utf16.count
                dest.lastInput=Date()
            } else {dest.expectedCaret=nil}
        } else if dest.input != nil {
            dest.failure="Фокус потерян · текст в меню"
            return
        }
        let source=CGEventSource(stateID:.privateState)
        for character in text {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier==pid,
                  !IsSecureEventInputEnabled(),
                  let down=CGEvent(keyboardEventSource:source,virtualKey:0,keyDown:true),
                  let up=CGEvent(keyboardEventSource:source,virtualKey:0,keyDown:false) else {
                dest.failure="Ввод остановлен · текст в меню"
                return
            }
            let units=Array(String(character).utf16)
            for event in [down,up] {
                event.flags=[]
                event.keyboardSetUnicodeString(stringLength:units.count,unicodeString:units)
                event.post(tap:.cghidEventTap)
            }
        }
    }
    func secureFocus(_ focus:AXUIElement)->Bool {
        var element:AXUIElement?=focus
        for _ in 0..<12 {
            guard let current=element else{return false}
            if secure(current){return true}
            element=parent(current)
        }
        return false
    }
    func applicationWillTerminate(_ notification:Notification){
        if let activationObserver {NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)}
        if AXIsProcessTrusted(){_ = bindMic(0)}
        recorder?.inputNode.removeTap(onBus:0);recorder?.stop()
    }
    func show(_ title:String,_ auto:Bool=true){
        hide?.cancel()
        meter.text=title
        if let frame=(NSScreen.screens.first{NSMouseInRect(NSEvent.mouseLocation,$0.frame,false)} ?? NSScreen.main)?.visibleFrame{
            panel.setFrameOrigin(NSPoint(x:frame.midX-175,y:prefs.positionTop ? frame.maxY-102 : frame.minY+12))
        }
        panel.orderFrontRegardless()
        if auto {
            let item=DispatchWorkItem{[weak self] in self?.panel.orderOut(nil)}
            hide=item
            DispatchQueue.main.asyncAfter(deadline:.now()+2.5,execute:item)
        }
    }
    @objc func toggle(){
        if recorder != nil {finish(true);return}
        guard !busy, ready else{return}
        if settingsWindow?.isKeyWindow==true && NSApp.isActive {
            show("Сначала выберите поле в нужном приложении")
            return
        }
        switch AVCaptureDevice.authorizationStatus(for:.audio){
        case .notDetermined:
            AVCaptureDevice.requestAccess(for:.audio){ok in DispatchQueue.main.async{self.show(ok ? "Готово · нажмите ещё раз" : "Нет доступа к микрофону")}}
            return
        case .authorized:break
        default:
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!);return
        }
        let frontPID=NSWorkspace.shared.frontmostApplication?.processIdentifier
        let ownPID=ProcessInfo.processInfo.processIdentifier
        let targetPID=frontPID==ownPID ? lastExternalPID : (frontPID ?? lastExternalPID)
        let dest=Destination(targetPID)
        if let pid=targetPID,let focus=dest.focusedElement {dest.input=focusedInput(focus,pid)}
        let stream=Speech()
        let engine=AVAudioEngine()
        let input=engine.inputNode
        let format=input.outputFormat(forBus:0)
        guard format.sampleRate>0,format.channelCount>0,format.commonFormat == .pcmFormatFloat32 else{
            show("Микрофон недоступен");return
        }
        let rate=Int(format.sampleRate)
        stream.onText={ [weak self,weak stream] _,text,final in
            guard let self,let stream,self.speech===stream else{return}
            let delta=dest.update(text,final)
            self.typeLive(delta,dest)
            if final && !dest.transcript.isEmpty {self.last=dest.transcript}
        }
        input.installTap(onBus:0,bufferSize:AVAudioFrameCount(rate/20),format:nil){[weak self,weak stream] buffer,_ in
            guard let ptr=buffer.floatChannelData?[0] else{return}
            let samples=Array(UnsafeBufferPointer(start:ptr,count:Int(buffer.frameLength)))
            DispatchQueue.main.async{
                guard let self,let stream,self.speech===stream,self.recorder != nil else{return}
                stream.feed(samples,rate)
                self.meter.bars=Array(self.meter.bars.dropFirst())+[stream.level]
            }
        }
        do {try engine.start()} catch {
            input.removeTap(onBus:0);show("Не удалось начать запись");return
        }
        recorder=engine;speech=stream;destination=dest
        status.button?.image=NSImage(systemSymbolName:"waveform.circle.fill",accessibilityDescription:"Идёт диктовка")
        let begin=ProcessInfo.processInfo.systemUptime
        meter.seconds=0
        meter.bars=Array(repeating:3,count:25)
        show("",false)
        let tick=Timer(timeInterval:0.3,repeats:true){[weak self] _ in
            MainActor.assumeIsolated {
                guard let self,let engine=self.recorder,let dest=self.destination else{return}
                self.meter.seconds=Int(ProcessInfo.processInfo.systemUptime-begin)
                if !dest.current() || !dest.sameWindow(){dest.changed=true}
                if !engine.isRunning || self.meter.seconds>=300 {self.finish(true)}
            }
        }
        timer=tick
        RunLoop.main.add(tick,forMode:.common)
    }
    func finish(_ insert:Bool){
        guard let engine=recorder,let stream=speech,let dest=destination else{return}
        timer?.invalidate();timer=nil
        engine.inputNode.removeTap(onBus:0);engine.stop();recorder=nil
        let image=art("Face")
        image.size=NSSize(width:15,height:16)
        image.isTemplate=true
        status.button?.image=image
        guard insert else{
            speech=nil;destination=nil;panel.orderOut(nil);prefs.models.resume();return
        }
        busy=true
        show("Завершаю…",false)
        stream.flush {
            self.busy=false;self.speech=nil;self.destination=nil
            self.prefs.models.resume()
            let transcript=dest.transcript.trimmingCharacters(in:.whitespacesAndNewlines)
            if transcript.isEmpty {self.show("Не слышно речи")}
            else {
                self.last=transcript
                if let reason=dest.failure {self.show(reason)}
                else {self.panel.orderOut(nil)}
            }
        }
    }
}
let application=NSApplication.shared
if CommandLine.arguments.contains("--preview"){
    try MainActor.assumeIsolated {
        let prefs=Preferences()
        prefs.models.preview()
        prefs.modelLoaded=true; prefs.ax=true; prefs.sendKeys=true; prefs.mic = .authorized
        prefs.keyAvailable=true; prefs.micKeyRegistered=true
        prefs.timerVisible=true; prefs.positionTop=false; prefs.style=0
        prefs.chord = .d; prefs.enabled=true
        @MainActor func export<V:View>(_ view:V,_ name:String) throws {
            let renderer=ImageRenderer(content:view)
            renderer.scale=2
            guard let cg=renderer.cgImage,
                let png=NSBitmapImageRep(cgImage:cg).representation(using:.png,properties:[:]) else {return}
            try png.write(to:URL(fileURLWithPath:"Previews/"+name+".png"))
        }
        @MainActor func render<V:View>(_ view:V,_ name:String, dark:Bool=false) throws {
            let frame=NSRect(x:0,y:0,width:700,height:510)
            let window=NSWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            window.appearance=NSAppearance(named:dark ? .darkAqua : .aqua)
            window.isReleasedWhenClosed=false
            let host=NSHostingView(rootView:view.environment(\.colorScheme,dark ? .dark : .light))
            window.contentView=host
            host.frame=frame
            host.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            RunLoop.main.run(until:Date(timeIntervalSinceNow:0.14))
            guard let bitmap=host.bitmapImageRepForCachingDisplay(in:frame) else {return}
            host.cacheDisplay(in:frame,to:bitmap)
            if let png=bitmap.representation(using:.png,properties:[:]) {
                try png.write(to:URL(fileURLWithPath:"Previews/"+name+".png"))
            }
            window.close()
        }
        for dark in [false,true] {
            prefs.windowTheme = dark ? .dark : .light
            for page in Page.allCases {
                prefs.page=page
                let name = dark ? (page == .general ? "Тёмная тема" : page.rawValue+" ночью") : page.rawValue
                try render(PreferencesView(prefs:prefs),name,dark:dark)
            }
        }
        try export(VoicePill(meter:Meter.sample(),prefs:prefs).frame(width:350,height:90),"Lira")
    }
    exit(0)
}
let app=MainActor.assumeIsolated { App() }
application.delegate=app
application.run()
