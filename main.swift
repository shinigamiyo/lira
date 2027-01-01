import Cocoa
import AVFoundation
import SwiftUI
import Carbon

@MainActor final class Microphone {
    private let stream: Speech
    private var port: AudioPort?
    private var engine: AVAudioEngine?
    private var health = InputHealth(start:ProcessInfo.processInfo.systemUptime)
    var interrupted: Bool { health.interrupted }

    init(_ stream: Speech) { self.stream = stream }

    func start() -> Bool {
        let engine = AVAudioEngine(), port = AudioPort(stream)
        guard startInput(engine,{ data, count, rate in
            guard let data, count > 0 else { return }
            port.push(Array(UnsafeBufferPointer(start:data,count:Int(count))),rate:Int(rate))
        }) != 0 else { port.close(); return false }
        self.engine = engine
        self.port = port
        return true
    }

    func poll(_ now:TimeInterval) -> InputHealth.Action {
        let result = health.check(now:now,running:engine?.isRunning == true,lastFrame:port?.lastFrame)
        if result == .restart {
            stop()
            _ = start()
        }
        return result
    }

    func stop() {
        port?.close()
        port = nil
        if let engine { stopInput(engine) }
        engine = nil
    }
}

final class Meter: ObservableObject {
    @Published var text = ""
    @Published var notice = ""
    @Published var reconnecting = false
    @Published var bars = Array(repeating:CGFloat(3),count:25)
    @Published var seconds = 0
    var phase:CGFloat = 0
    var deferred = true
    var stop: ()->Void = {}
    var cancel: ()->Void = {}
}
@MainActor final class App: NSObject, NSApplicationDelegate,NSMenuDelegate {
    let meter=Meter()
    let panel=NSPanel(contentRect:NSMakeRect(0,0,530,102),styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
    let status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
    var recorder:Microphone? {didSet {prefs.recording = recorder != nil}}
    var typing:DraftSession?
    var delivery = DeliveryStatus()
    var decodeGap = false
    var remainder:String?
    var speech:Speech?
    var destination:Destination?
    var timer:Timer?
    let prefs=Preferences()
    var settingsWindow:NSWindow?
    var last="" { didSet {remainder = nil; prefs.hasLast = !last.isEmpty; prefs.lastMessage=""} }
    var ready:Bool {prefs.modelLoaded}
    var busy=false
    var hide:DispatchWorkItem?
    var micKey:EventHotKeyRef?, fallback:EventHotKeyRef?
    var activationObserver:NSObjectProtocol?
    var lastExternalPID:pid_t?
    func applicationDidFinishLaunching(_ notification:Notification){
        // Applies only to this process. A stalled editor must not block capture setup.
        AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(),0.20)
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
        panel.contentView=NSHostingView(rootView:VoicePill(meter:meter,prefs:prefs).frame(width:530,height:102))
        if let active=NSWorkspace.shared.frontmostApplication,active.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            lastExternalPID=active.processIdentifier
            ElectronFocus.prepare(active)
        }
        meter.stop={[weak self] in
            guard let self, let typing=self.typing else {return}
            self.finish(true, mode:typing.afterStop ? .save : .insert)
        }
        meter.cancel={[weak self] in self?.finish(false)}
        activationObserver=NSWorkspace.shared.notificationCenter.addObserver(forName:NSWorkspace.didActivateApplicationNotification,object:nil,queue:.main){[weak self] note in
            MainActor.assumeIsolated {
                guard let self,let active=note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else{return}
                let ownPID=ProcessInfo.processInfo.processIdentifier
                guard active.processIdentifier != ownPID else{return}
                self.lastExternalPID=active.processIdentifier
                ElectronFocus.prepare(active)
                if let target=self.destination?.pid,active.processIdentifier != target {self.destination?.changed=true}
            }
        }
        let face=art("Face")
        face.size=NSSize(width:20,height:17)
        face.isTemplate=true
        face.accessibilityDescription="Угу"
        status.button?.image=face
        status.button?.setAccessibilityLabel("Угу")
        status.button?.toolTip="Угу · Диктовка"
        let menu=NSMenu()
        menu.delegate=self
        status.menu=menu
        var types = [kEventHotKeyPressed,kEventHotKeyReleased].map {
            EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32($0))
        }
        InstallEventHandler(GetApplicationEventTarget(),{_,event,_ in
            guard let event else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            guard GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),
                                    nil,MemoryLayout<EventHotKeyID>.size,nil,&key) == noErr,
                  key.signature == 1234 else { return OSStatus(eventNotHandledErr) }
            let id = key.id, time = GetEventTime(event)
            let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            DispatchQueue.main.async { app.handleKey(id,down:down,time:time) }
            return noErr
        },2,&types,nil,nil)
        prefs.refresh()
        prefs.onSwitch={ [weak self] value in
            self?.prefs.enabled=value
            UserDefaults.standard.set(!value,forKey:"disableMic")
            self?.syncKeys()
        }
        prefs.onShortcut={ [weak self] chord in self?.chooseChord(chord) }
        prefs.onAccess={ [weak self] index in self?.request(index) }
        prefs.onCopy={ [weak self] in self?.copyLast() }
        prefs.onClear={ [weak self] in self?.last="";self?.prefs.lastMessage="Последняя фраза удалена из Угу" }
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
            // A readiness check with no names, utterances, audio or editor contents.
            NSLog("Угу readiness model=%d mic=%d accessibility=%d typing=%d",
                  models.ready ? 1 : 0, self.prefs.mic == .authorized ? 1 : 0,
                  self.prefs.ax ? 1 : 0, self.prefs.sendKeys ? 1 : 0)
            if models.failed && models.ready {return}
            if self.recorder == nil && !self.busy {
                self.show(models.ready ? (self.prefs.permitsInput ? "Готова к диктовке" : "Проверьте разрешения Угу") : "Выберите модель в настройках")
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
            prefs.shortcutError="Сочетание \(chord.name) занято. Выберите другое."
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
        var mapped=0
        if prefs.enabled {
            if micKey==nil {RegisterEventHotKey(UInt32(kVK_F18),0,EventHotKeyID(signature:1234,id:1),GetApplicationEventTarget(),0,&micKey)}
            if micKey != nil && AXIsProcessTrusted(){mapped=Int(bindMic(1))}
        } else {
            if AXIsProcessTrusted(){_ = bindMic(0)}
            if let key=micKey {UnregisterEventHotKey(key);micKey=nil}
        }
        if prefs.mappedKeyboards != mapped {prefs.mappedKeyboards=mapped}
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
            add(typing?.afterStop == true ? "Отменить диктовку" : "Отменить остаток","xmark.circle",#selector(cancel))
        } else if ready {
            let item=add("Начать диктовку","mic",#selector(toggle))
            if fallback != nil {
                item.keyEquivalent=prefs.chord == .space ? " " : prefs.chord.rawValue.lowercased()
                item.keyEquivalentModifierMask=[.control,.option]
            }
        } else {add(prefs.modelError ? "Нет модели" : "Загружаю модель…","cpu",nil)}
        if remainder != nil && recorder == nil && !busy {add("Скопировать только остаток","doc.on.clipboard",#selector(copyRemainder))}
        if !last.isEmpty {add("Скопировать последний текст","doc.on.doc",#selector(copyLast))}
        menu.addItem(.separator())
        if recorder == nil && !busy {
            if prefs.missing > 0 {add("Проверить разрешения…","lock.shield",#selector(showAccess))}
            let modelName = prefs.models.current?.name ?? "Выбрать модель…"
            add(modelName,"cpu",#selector(showModels))
            let live = prefs.liveTyping
            let mode = add("Живая печать","keyboard",#selector(toggleLive))
            mode.state = live ? .on : .off
            mode.toolTip = "Если выключено, текст появится в поле целиком после остановки."
            let paste = add(live ? "Резервная вставка через буфер" : "Вставка через буфер после остановки","doc.on.clipboard",#selector(togglePaste))
            paste.state = UserDefaults.standard.bool(forKey:"disablePasteFallback") ? .off : .on
            paste.toolTip = "Угу восстанавливает прежний буфер. История буфера может сохранить фразу."
            let themes = NSMenu(title:"Тема капсулы")
            for (index,title) in ["Авто","Светлая","Графит"].enumerated() {
                let item = themes.addItem(withTitle:title,action:#selector(setPillTheme(_:)),keyEquivalent:"")
                item.target = self
                item.tag = index
                item.state = prefs.style == index ? .on : .off
            }
            add("Тема капсулы","circle.lefthalf.filled",nil).submenu = themes
            add("Настройки…","gearshape",#selector(showPreferences),",")
        }
        add("Завершить Угу","power",#selector(quit),"q")
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        showPreferences()
        return false
    }
    @objc func setPillTheme(_ sender:NSMenuItem) {
        guard (0...2).contains(sender.tag) else {return}
        prefs.style = sender.tag
        prefs.saveStyle()
    }
    @objc func toggleLive() {
        prefs.chooseInput(!prefs.liveTyping)
    }
    @objc func togglePaste() {
        let defaults = UserDefaults.standard
        defaults.set(!defaults.bool(forKey:"disablePasteFallback"),forKey:"disablePasteFallback")
    }
    @objc func showModels(){prefs.page = .engine;showPreferences()}
    @objc func showAccess(){prefs.page = .access;showPreferences()}
    @objc func showPreferences(){
        guard recorder == nil && !busy else{return}
        prefs.refresh()
        prefs.models.refresh()
        if settingsWindow == nil {
            let window=SettingsWindow(contentRect:NSRect(origin:.zero,size:PreferencesView.size),
                styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView], backing:.buffered,defer:false)
            window.appearance=prefs.windowTheme.appearance
            window.title="Настройки Угу"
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
            frame.size = PreferencesView.size
            frame.origin.y = top-frame.height
            window.setFrame(window.constrainFrameRect(frame,to:window.screen),display:false)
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
    @objc func copyLast(){ copy(last, message:"Текст скопирован") }
    @objc func copyRemainder(){
        guard let remainder else {return}
        copy(remainder, message:"Остаток скопирован")
    }
    private func copy(_ text:String, message:String){
        guard !text.isEmpty else{return}
        NSPasteboard.general.clearContents()
        let ok=NSPasteboard.general.setString(text,forType:.string)
        prefs.lastMessage=ok ? message : "Не удалось скопировать"
        if recorder==nil && !busy && settingsWindow?.isKeyWindow != true {show(prefs.lastMessage)}
    }
    func applicationWillTerminate(_ notification:Notification){
        if let activationObserver {NSWorkspace.shared.notificationCenter.removeObserver(activationObserver)}
        if AXIsProcessTrusted(){_ = bindMic(0)}
        destination?.changed = true; typing?.cancel(); speech?.cancel(); recorder?.stop()
    }
    func show(_ title:String,_ auto:Bool=true){
        hide?.cancel()
        meter.text=title
        if let frame=(NSScreen.screens.first{NSMouseInRect(NSEvent.mouseLocation,$0.frame,false)} ?? NSScreen.main)?.visibleFrame{
            panel.setFrameOrigin(NSPoint(x:frame.midX-265,y:prefs.positionTop ? frame.maxY-114 : frame.minY+12))
        }
        panel.orderFrontRegardless()
        if auto {
            let item=DispatchWorkItem{[weak self] in self?.panel.orderOut(nil)}
            hide=item
            DispatchQueue.main.asyncAfter(deadline:.now()+2.5,execute:item)
        }
    }
    private var keyState = DictationKey()
    private weak var heldRecording:Microphone?
    func handleKey(_ id:UInt32,down:Bool,time:TimeInterval) {
        if down {
            guard keyState.press(id,at:time) else {return}
            let starting = recorder == nil
            toggle()
            heldRecording = starting ? recorder : nil
        } else if keyState.release(id,at:time), let heldRecording, recorder === heldRecording {
            finish(true)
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
        let dest = Destination(targetPID)
        let stream = Speech()
        let mic = Microphone(stream)
        let writer = DraftSession(field:dest,initial:dest.initial,afterStop:!prefs.liveTyping) { [weak self,weak stream] result in
            guard let self,let stream,self.speech === stream else { return }
            if let reason = result.failure, self.delivery.failure != reason {
                NSLog("Угу input: %@", reason)
            }
            self.delivery = result
            self.updateNotice()
        }
        stream.onText = { [weak self,weak stream] _,text,final in
            guard let self,let stream,self.speech === stream else { return }
            writer.receive(text,final:final)
            if writer.afterStop { self.updateNotice(); return }
            if final && !writer.transcript.isEmpty {
                self.last = writer.transcript
                self.remainder = self.delivery.remainder(in:self.last)
            }
        }
        stream.onDecodeError = { [weak self,weak stream] in
            guard let self,let stream,self.speech === stream else { return }
            self.decodeGap = true
            dest.changed = true
            self.updateNotice()
        }
        stream.onLevel = { [weak self,weak mic] level in
            guard let self,let mic,self.recorder === mic else { return }
            self.meter.phase += 0.06 + max(0,level-3)*0.008
            self.meter.bars = Array(self.meter.bars.dropFirst()) + [level]
        }
        meter.deferred = writer.afterStop
        meter.phase = 0
        guard mic.start() else { stream.cancel(); show("Микрофон недоступен"); return }
        recorder = mic; speech = stream; destination = dest; typing = writer
        delivery = DeliveryStatus()
        decodeGap = false
        meter.reconnecting = false
        meter.notice = ""
        status.button?.image = NSImage(systemSymbolName:"waveform.circle.fill",accessibilityDescription:"Идёт диктовка")
        let begin = ProcessInfo.processInfo.systemUptime
        meter.seconds = 0
        meter.bars = Array(repeating:3,count:25)
        show("",false)
        let tick = Timer(timeInterval:0.3,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self,let mic = self.recorder,let dest = self.destination else { return }
                let now = ProcessInfo.processInfo.systemUptime
                self.meter.seconds = Int(now - begin)
                if !dest.current() || dest.windowChanged { dest.changed = true }
                let action = mic.poll(now)
                if action == .end { self.finish(true); return }
                self.meter.reconnecting = action != .ok
                self.updateNotice()
            }
        }
        timer = tick
        RunLoop.main.add(tick,forMode:.common)
    }

    func updateNotice() {
        guard let mic = recorder else { return }
        let message: String
        if meter.reconnecting { message = "Подключаю микрофон…" }
        else if decodeGap { message = "Пропуск в речи. Печать на паузе" }
        else if destination?.changed == true { message = "Окно изменилось. Запись идёт" }
        else if let failure = delivery.failure {
            message = failure.components(separatedBy:" · ").first! + ". Запись идёт"
        }
        else if typing?.pending == true { message = "Жду редактор. Запись идёт" }
        else if mic.interrupted { message = "Запись идёт. Был перерыв" }
        else if delivery.unverified { message = "Проверьте текст в поле" }
        else if delivery.finalOnly { message = "Ввод после паузы" }
        else if let writer = typing, writer.afterStop {
            message = writer.preview.isEmpty ? "Говорите…" : VoicePill.lines(writer.preview)
        } else { message = "" }
        if meter.notice != message { meter.notice = message }

    }

    func finish(_ insert:Bool, mode:FinishMode = .insert) {
        guard let mic = recorder,let stream = speech,let writer = typing else { return }
        timer?.invalidate(); timer = nil
        if !insert {
            destination?.changed = true
            writer.cancel()
            stream.cancel()
        }
        mic.stop()
        recorder = nil
        meter.notice = ""
        let image = art("Face")
        image.size = NSSize(width:20,height:17)
        image.isTemplate = true
        status.button?.image = image
        guard insert else {
            speech = nil; destination = nil; typing = nil
            panel.orderOut(nil)
            prefs.models.resume()
            return
        }
        busy = true
        show("Завершаю…",false)
        let interrupted = mic.interrupted
        stream.flush { [weak self] in
            writer.drain(mode:mode) { result in
                guard let self else { return }
                self.busy = false; self.speech = nil; self.destination = nil; self.typing = nil
                self.prefs.models.resume()
                let transcript = writer.transcript
                if !transcript.isEmpty {
                    self.last = transcript
                    self.remainder = self.decodeGap ? nil : result.remainder(in:transcript)
                }
                if interrupted || self.decodeGap {
                    self.show(transcript.isEmpty ? "Запись прервалась · нет текста" : "Был пропуск · проверьте текст в меню")
                } else if transcript.isEmpty { self.show("Не слышно речи") }
                else if mode == .save { self.show("Сохранено · скопируйте в меню Угу") }
                else if self.remainder != nil { self.show("Остаток можно скопировать в меню") }
                else if let reason = result.failure { self.show(reason) }
                else if result.unverified { self.show("Проверьте поле · текст в меню") }
                else { self.panel.orderOut(nil) }
            }
        }
    }
}
import CoreText
if let url = Bundle.main.url(forResource:"Onest", withExtension:"ttf") {
    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
}
let application=NSApplication.shared
if CommandLine.arguments.contains("--preview"){
    try MainActor.assumeIsolated {
        let prefs=Preferences(preview:true)
        prefs.modelLoaded=true; prefs.ax=true; prefs.sendKeys=true; prefs.mic = .authorized
        prefs.keyAvailable=true; prefs.mappedKeyboards=1
        prefs.timerVisible=true; prefs.positionTop=false; prefs.style=0; prefs.look=2
        prefs.chord = .d; prefs.enabled=true
        @MainActor func export<V:View>(_ view:V,_ name:String) throws {
            let renderer=ImageRenderer(content:view)
            renderer.scale=2
            guard let cg=renderer.cgImage,
                let png=NSBitmapImageRep(cgImage:cg).representation(using:.png,properties:[:]) else {return}
            try png.write(to:URL(fileURLWithPath:"Previews/"+name+".png"))
        }
        @MainActor func render<V:View>(_ view:V,_ name:String, dark:Bool=false) throws {
            // Match Retina scale even when the current monitor has a 1x backing store.
            let themed = view.environment(\.colorScheme,dark ? .dark : .light)
                .environment(\.displayScale,2).environment(\.appearsActive,true)
            try export(themed,name)
        }
        if CommandLine.arguments.contains("--silk") {
            prefs.style = 2
            let sample = Meter.sample()
            let words = "Удерживайте клавишу микрофона и отпустите её после диктовки.".split(separator:" ")
            let starts:[Double] = [0,0.42,0.81,1.3,1.85,2.38,3.32,3.8,4.35]
            for i in 0..<90 {
                let t = Double(i)/15
                let power = starts.map { exp(-pow(($0-t)/0.17,2)) }.max() ?? 0
                sample.bars = Array(repeating:CGFloat(3+22*power),count:25)
                sample.phase = t*3
                sample.seconds = Int(t)
                sample.notice = VoicePill.lines(words.prefix(starts.filter{$0<=t}.count).joined(separator:" "))
                try export(VoicePill(meter:sample,prefs:prefs).frame(width:530,height:102).background(Color(red:0.87,green:0.92,blue:0.97)),"Silk-\(i)")
            }
            return
        }
        for dark in [false,true] {
            prefs.windowTheme = dark ? .dark : .light
            for page in Page.allCases {
                prefs.page=page
                let name = dark ? (page == .general ? "Тёмная тема" : page.rawValue+" ночью") : page.rawValue
                try render(PreferencesView(prefs:prefs),name,dark:dark)
            }
        }
        if CommandLine.arguments.contains("--panels-only") { return }
        if CommandLine.arguments.contains("--settings") {
            precondition(prefs.usesMicKey && prefs.state == "Готово")
            prefs.enabled=false
            precondition(!prefs.usesMicKey && prefs.state == "Готово")
            prefs.page = .general; prefs.windowTheme = .light
            prefs.chord = .space
            try render(PreferencesView(prefs:prefs),"Alternative")
            prefs.enabled=true
            prefs.mappedKeyboards=0
            precondition(!prefs.usesMicKey && prefs.state=="Готово")
            prefs.keyAvailable=false
            precondition(prefs.state=="Через меню")
            prefs.keyAvailable=true
            prefs.style=1
            try export(VoicePill(meter:Meter.sample(),prefs:prefs).frame(width:388,height:106),"Silk")
            prefs.style=0
            prefs.mappedKeyboards=0; prefs.chord = .space; prefs.ax=false; prefs.hasLast=true
            prefs.shortcutError="Сочетание \(Chord.d.name) занято. Выберите другое."
            precondition(!prefs.usesMicKey && prefs.state == "Нужен доступ")
            try render(PreferencesView(prefs:prefs),"Shortcut")
            prefs.page = .access; prefs.mic = .notDetermined; prefs.sendKeys=false
            try render(PreferencesView(prefs:prefs),"Access")
            prefs.page = .general; prefs.keyAvailable=false; prefs.modelLoaded=false; prefs.modelError=true
            precondition(prefs.state == "Нет модели")
            try render(PreferencesView(prefs:prefs),"Setup")
            prefs.page = .bubble; prefs.positionTop=true; prefs.style=2; prefs.timerVisible=false
            try render(PreferencesView(prefs:prefs),"Position")
            return
        }
        try export(VoicePill(meter:Meter.sample(),prefs:prefs).frame(width:530,height:102),"Угу")
        let speech = Meter.sample()
        speech.seconds = 74
        speech.notice = VoicePill.lines("Удерживайте клавишу микрофона и отпустите её после диктовки.")
        let long = VoicePill.lines(String(repeating:"Предыдущие слова ",count:30) + "виден конец фразы")
        precondition(long.hasSuffix("виден конец фразы") || long.replacingOccurrences(of:"\n",with:" ").hasSuffix("виден конец фразы"))
        precondition(long.split(separator:"\n").count == 2)
        precondition(VoicePill.lines(String(repeating:"Ш",count:90)+"Я").hasSuffix("Я"))
        for style in [1,2] {
            prefs.style = style
            try export(VoicePill(meter:speech,prefs:prefs).frame(width:530,height:102),"Capsule-\(style)")
        }
        let warning = Meter.sample()
        warning.seconds = 610
        warning.notice = "Печать остановлена. Запись идёт"
        try export(VoicePill(meter:warning,prefs:prefs).frame(width:530,height:102),"Recovery")
    }
    exit(0)
}
let app=MainActor.assumeIsolated { App() }
application.delegate=app
application.run()
