import Cocoa
import SwiftUI
import AVFoundation
import Carbon

// This menu bar app has no global File menu to handle a window-close shortcut.
final class SettingsWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
           event.charactersIgnoringModifiers?.lowercased() == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with:event)
    }
    override func cancelOperation(_ sender: Any?) {performClose(sender)}
}

enum Page: String, CaseIterable {
    case general = "Диктовка"
    case bubble = "Капсула"
    case access = "Разрешения"
    case engine = "Модели"
    var symbol: String {
        switch self {
        case .general: return "mic"
        case .bubble: return "waveform"
        case .access: return "lock.shield"
        case .engine: return "cpu"
        }
    }
}

enum Chord: String, CaseIterable {
    case d = "D", space = "Пробел", r = "R"
    var code: UInt32 {
        switch self {
        case .d: return UInt32(kVK_ANSI_D)
        case .space: return UInt32(kVK_Space)
        case .r: return UInt32(kVK_ANSI_R)
        }
    }
    var name: String { "⌃ ⌥ " + rawValue }
}

enum WindowTheme: String, CaseIterable {
    case system, light, dark
    var name: String {
        switch self {
        case .system: return "Как в macOS"
        case .light: return "Светлая тема"
        case .dark: return "Тёмная тема"
        }
    }
    var symbol: String {
        switch self {
        case .system: return "display"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }
    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named:.aqua)
        case .dark: return NSAppearance(named:.darkAqua)
        }
    }
}

@MainActor final class Preferences: ObservableObject {
    let models: ModelLibrary
    @Published var page = Page.general
    @Published var positionTop = false
    @Published var timerVisible = true
    @Published var windowTheme = WindowTheme.dark
    @Published var style = 0
    @Published var enabled = true
    @Published var chord = Chord.d

    init(preview: Bool = false) {
        if preview {
            // Render examples without looking at installed models or personal preferences.
            let empty = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            models = ModelLibrary(store: ModelStore(root:empty, shared:empty))
            models.preview()
            return
        }
        models = ModelLibrary()
        let defaults = UserDefaults.standard
        positionTop = defaults.bool(forKey:"top")
        timerVisible = !defaults.bool(forKey:"hideTime")
        windowTheme = WindowTheme(rawValue:defaults.string(forKey:"windowTheme") ?? "") ?? .dark
        style = defaults.integer(forKey:"pillStyle")
        enabled = !defaults.bool(forKey:"disableMic")
        chord = Chord(rawValue:defaults.string(forKey:"chord") ?? "") ?? .d
    }

    @Published var shortcutError = ""
    @Published var keyAvailable = false
    @Published var mappedKeyboards = 0
    var micKeyRegistered:Bool {mappedKeyboards > 0}
    @Published var modelLoaded = false
    @Published var modelError = false
    @Published var mic: AVAuthorizationStatus = .notDetermined
    @Published var ax = false
    @Published var sendKeys = false
    @Published var hasLast = false
    @Published var lastMessage = ""
    let demo = Bundle.main.url(forResource:"Lira",withExtension:"html")
    var onTheme: (WindowTheme) -> Void = {_ in}
    func chooseTheme(_ choice:WindowTheme) {
        windowTheme = choice
        UserDefaults.standard.set(choice.rawValue,forKey:"windowTheme")
        onTheme(choice)
    }
    var onSwitch: (Bool) -> Void = {_ in}
    var onShortcut: (Chord) -> Void = {_ in}
    var onAccess: (Int) -> Void = {_ in}
    var onCopy: () -> Void = {}
    var onClear: () -> Void = {}

    var permitsInput: Bool { mic == .authorized && sendKeys && ax }
    var missing: Int { (ax ? 0 : 1) + (sendKeys ? 0 : 1) + (mic == .authorized ? 0 : 1) }
    var state: String {
        if modelError {return "Нет модели"}
        if !modelLoaded {return "Загрузка…"}
        if !permitsInput {return "Нужен доступ"}
        if !keyAvailable && !(enabled && micKeyRegistered && ax) {return "Через меню"}
        return "Готово"
    }
    func refresh() {
        let auth = AVCaptureDevice.authorizationStatus(for:.audio)
        let trusted = AXIsProcessTrusted()
        let post = CGPreflightPostEventAccess()
        if mic != auth {mic = auth}
        if trusted != ax {ax = trusted}
        if post != sendKeys {sendKeys = post}
    }
    func saveStyle() {
        let defaults = UserDefaults.standard
        defaults.set(positionTop,forKey:"top")
        defaults.set(!timerVisible,forKey:"hideTime")
        defaults.set(style,forKey:"pillStyle")
    }
}

private extension Color {
    init(rgb value: UInt32) {
        self.init(.sRGB,red:Double(value >> 16)/255, green:Double((value >> 8) & 255)/255, blue:Double(value & 255)/255)
    }
}
private let ink = Color(rgb:0x0A131F)
private let sky = Color(rgb:0x81D4FF)
private let blue = Color(rgb:0x006AA9)
private let liveLight = Color(rgb:0xC0FF3D)

func art(_ file: String) -> NSImage {
    if let url = Bundle.main.url(forResource:file,withExtension:"png"),
       let image = NSImage(contentsOf:url) {return image}
    return NSImage(size:NSSize(width:16,height:16))
}

private struct Silk: Shape {
    var amplitude: CGFloat
    var phase: CGFloat
    var animatableData: AnimatablePair<CGFloat,CGFloat> {
        get { .init(amplitude,phase) }
        set { amplitude=newValue.first; phase=newValue.second }
    }
    func path(in rect:CGRect) -> Path {
        var path = Path()
        for lane in 0..<11 {
            let k = CGFloat(lane)
            path.move(to:CGPoint(x:rect.minX,y:rect.midY))
            for j in 1...96 {
                let u = CGFloat(j)/96
                let envelope = sin(.pi*u)
                let carrier = sin(13*u-phase+k*0.21)
                let beat = cos(3*u+phase*0.4+k*0.095)
                let y = rect.midY + amplitude*envelope*carrier*beat
                path.addLine(to:CGPoint(x:rect.minX+u*rect.width,y:y))
            }
        }
        return path
    }
}

struct VoicePill: View {
    @ObservedObject var meter: Meter
    @ObservedObject var prefs: Preferences
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) var reduce
    var dark: Bool {prefs.style == 2 || (prefs.style == 0 && scheme == .dark)}
    var accent: Color {dark ? sky : blue}
    var foreground: Color {dark ? .white : ink}

    // Build complete lines once per recognition update, never on audio meter ticks.
    static func lines(_ raw: String) -> String {
        let font = NSFont.systemFont(ofSize:15,weight:.medium)
        func fits(_ s:String) -> Bool {
            (s as NSString).size(withAttributes:[.font:font]).width <= 282
        }
        var rows = [String]()
        for token in raw.split(whereSeparator: { $0.isWhitespace }) {
            var word = String(token)
            if let last = rows.last, fits(last + " " + word) {
                rows[rows.count-1] = last + " " + word
            } else {
                if !fits(word) {
                    word = String(word.suffix(48))
                    while !word.isEmpty && !fits("…" + word) { word.removeFirst() }
                    word = "…" + word
                }
                rows.append(word)
            }
        }
        return rows.suffix(2).joined(separator:"\n")
    }

    private var silk: some View {
        let volume = max(0, (meter.bars.suffix(3).max() ?? 3)-3)/22
        let strength:CGFloat = meter.reconnecting ? 0 : (reduce ? 0.35 : volume)
        let colors = dark ? [sky,Color(rgb:0xB4B1FF),Color(rgb:0xEFB6EF),sky] : [accent,Color(rgb:0x7365DF),Color(rgb:0xBF69C1),accent]
        return Silk(amplitude:1.4+strength*9, phase:reduce ? 0 : meter.phase)
            .stroke(LinearGradient(colors:colors,startPoint:.leading,endPoint:.trailing),lineWidth:0.72)
            .frame(height:22)
            .animation(reduce ? nil : .linear(duration:0.085),value:meter.phase)
            .accessibilityHidden(true)
    }

    private var clock: some View {
        HStack(spacing:5) {
            Circle().fill(meter.reconnecting ? accent : liveLight).frame(width:6,height:6)
                .overlay(Circle().strokeBorder(ink.opacity(dark ? 0 : 0.35),lineWidth:1))
                .accessibilityLabel(meter.reconnecting ? "Нет сигнала" : "Запись")
            if prefs.timerVisible {
                Text(String(format:"%d:%02d",meter.seconds/60,meter.seconds%60))
                    .font(.system(size:12,weight:.medium,design:.rounded)).monospacedDigit()
                    .contentTransition(reduce ? .identity : .numericText())
                    .animation(reduce ? nil : .easeOut(duration:0.18),value:meter.seconds)
            }
        }.foregroundStyle(foreground.opacity(0.82))
    }

    var body: some View {
        let expanded = meter.text.isEmpty && !meter.notice.isEmpty
        HStack(spacing:12) {
            if meter.text.isEmpty {
                if expanded {
                    VStack(alignment:.leading,spacing:0) {
                        silk
                        Text(verbatim:meter.notice).font(.system(size:15,weight:.medium))
                            .lineLimit(2).lineSpacing(3).truncationMode(.head)
                            .multilineTextAlignment(.leading)
                            .frame(width:292,height:44,alignment:.leading)
                    }.padding(.leading,8)
                } else {
                    silk.frame(width:132).padding(.leading,6)
                }
                clock.frame(width:prefs.timerVisible ? 57 : 10)
                HStack(spacing:7) {
                    Button(action:meter.cancel) {
                        Image(systemName:"xmark").font(.system(size:12,weight:.semibold))
                            .foregroundStyle(foreground.opacity(0.65))
                            .frame(width:30,height:32).contentShape(Rectangle())
                    }.help(meter.deferred ? "Отменить диктовку" : "Отменить остаток")
                        .accessibilityLabel("Отменить диктовку")
                    let label = meter.deferred ? "Сохранить в Lira без вставки" : "Завершить диктовку"
                    Button(action:meter.stop) {
                        Image(systemName:"checkmark").font(.system(size:14,weight:.bold))
                            .foregroundStyle(ink)
                            .frame(width:36,height:36).background(sky,in:Circle())
                    }.help(label).accessibilityLabel(label)
                }
            } else {
                if meter.text == "Завершаю…" {
                    Image(systemName:"waveform").foregroundStyle(accent)
                        .symbolEffect(.variableColor.iterative.reversing,isActive:!reduce)
                        .padding(.leading,8)
                } else {
                    Image(nsImage:art("Face")).renderingMode(.template).resizable().interpolation(.none)
                        .frame(width:17,height:18).foregroundStyle(accent).padding(.leading,7)
                }
                Text(meter.text).lineLimit(2).fixedSize(horizontal:false,vertical:true)
                    .padding(.trailing,8)
            }
        }
        .buttonStyle(.plain).foregroundStyle(foreground).font(.system(size:13,weight:.medium))
        .padding(.horizontal,11).frame(height:expanded ? 82 : 54)
        .background(RoundedRectangle(cornerRadius:27).fill((dark ? Color(rgb:0x404249) : Color.white).opacity(0.98)).shadow(color:.black.opacity(0.16),radius:9,y:4))
        .overlay(RoundedRectangle(cornerRadius:27).strokeBorder(foreground.opacity(0.12),lineWidth:1))
    }

}

extension Meter {
    static func sample() -> Meter {
        let meter = Meter()
        meter.seconds = 8
        meter.bars = [3,6,9,15,8,4,10,20,25,21,11,6,11,19,24,14,9,4,8,17,22,12,8,5,3]
        return meter
    }
}

struct PreferencesView: View {
    @ObservedObject var prefs: Preferences
    @StateObject private var example = Meter.sample()
    @Environment(\.colorScheme) private var scheme
    private var accent: Color {scheme == .dark ? sky : blue}
    private var surface: Color {scheme == .dark ? Color(rgb:0x131A22) : .white}
    private var backdrop: Color {scheme == .dark ? Color(rgb:0x090D12) : .white}
    private var rail: Color {scheme == .dark ? Color(rgb:0x0E141B) : Color(rgb:0xF3F8FC)}
    private var selected: Color {scheme == .dark ? Color(rgb:0x193449) : Color(rgb:0xDCEFFE)}

    private var themeSwitcher: some View {
        HStack(spacing:2) {
            ForEach(WindowTheme.allCases,id:\.self) { choice in
                let active = prefs.windowTheme == choice
                Button {prefs.chooseTheme(choice)} label: {
                    Image(systemName:choice.symbol)
                        .font(.system(size:13,weight:.medium))
                        .frame(maxWidth:.infinity).frame(height:28)
                        .foregroundStyle(active ? accent : .secondary)
                        .background(active ? surface : .clear,in:RoundedRectangle(cornerRadius:7))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .accessibilityLabel(choice.name)
                    .accessibilityAddTraits(active ? .isSelected : [])
                    .help(choice.name)
            }
        }.padding(3).background(Color.primary.opacity(0.066),in:RoundedRectangle(cornerRadius:10))
            .accessibilityElement(children:.contain).accessibilityLabel("Тема окна")
    }

    var body: some View {
        HStack(spacing:0) {
            VStack(alignment:.leading,spacing:0) {
                HStack(spacing:10) {
                    Image(nsImage:art("Brand")).resizable().frame(width:35,height:35)
                    Text("Lira").font(.system(size:24,weight:.bold)).tracking(-1.1)
                }.padding(.leading,10).padding(.bottom,29)
                ForEach(Page.allCases,id:\.self) { page in
                    Button { prefs.page = page } label: {
                        HStack(spacing:10) {
                            Image(systemName:page.symbol).font(.system(size:14,weight:.medium)).frame(width:20)
                            Text(page.rawValue).font(.system(size:13,weight:prefs.page==page ? .semibold : .regular))
                            Spacer()
                            if (page == .access && prefs.missing > 0) || (page == .engine && prefs.modelError) {
                                Image(systemName:"exclamationmark.circle.fill").foregroundStyle(accent).font(.system(size:12))
                            }
                        }.foregroundStyle(prefs.page == page ? accent : .primary)
                            .padding(.horizontal,10).frame(height:36)
                            .background(prefs.page == page ? selected : .clear,in:RoundedRectangle(cornerRadius:9))
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).padding(.bottom,4)
                        .accessibilityAddTraits(prefs.page == page ? .isSelected : [])
                }
                Spacer()
                themeSwitcher.padding(.horizontal,7).padding(.bottom,19)
                if let url = prefs.demo {
                    Button {NSWorkspace.shared.open(url)} label: {
                        Label("Демо Lira", systemImage:"play.circle")
                    }.buttonStyle(.plain).foregroundStyle(accent).padding(.horizontal,11).padding(.bottom,15).help("Открыть пример в браузере без записи голоса")
                }
                Divider().padding(.horizontal,10)
                HStack(spacing:7) {
                    Image(systemName:"macbook").font(.system(size:14))
                    Text("Локально на Mac").font(.system(size:12,weight:.medium))
                }.foregroundStyle(.secondary).padding(.leading,10).padding(.top,16)
            }
            .padding(.horizontal,12).padding(.top,51).padding(.bottom,22)
            .frame(width:184).background(rail)
            Rectangle().fill(Color.primary.opacity(0.075)).frame(width:1).background(rail)
            VStack(alignment:.leading,spacing:18) {
                HStack(spacing:8) {
                    Text(prefs.page.rawValue).font(.system(size:25,weight:.bold)).tracking(-0.65)
                    Spacer()
                    Button {
                        if prefs.modelError {prefs.page = .engine}
                        else if !prefs.permitsInput {prefs.page = .access}
                        else {prefs.page = .engine}
                    } label: {
                        HStack(spacing:6) {
                            Image(systemName:prefs.state == "Готово" ? "checkmark.circle.fill" : "info.circle")
                                .font(.system(size:12)).foregroundStyle(accent)
                            Text(prefs.state).font(.system(size:12,weight:.medium))
                        }.foregroundStyle(.secondary)
                    }.buttonStyle(.plain).help("Состояние диктовки")
                }
                switch prefs.page {
                case .general: general
                case .bubble: bubble
                case .access: permissions
                case .engine: ModelSettings(prefs:prefs, library:prefs.models, accent:accent, surface:surface)
                }
                Spacer(minLength:0)
            }.padding(.top,44).padding(.horizontal,28).padding(.bottom,18)
                .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                .background(backdrop)
        }.frame(width:700,height:510).ignoresSafeArea()
            .tint(accent).font(.system(size:13))
    }

    private func group<Content:View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment:.leading,spacing:0,content:content).padding(.horizontal,16)
            .frame(maxWidth:.infinity,alignment:.leading).background(surface,in:RoundedRectangle(cornerRadius:14))
            .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(.primary.opacity(0.07)))
    }

    private func detail(_ title:String, _ note:String) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(title).font(.system(size:13,weight:.medium))
            Text(note).font(.system(size:12)).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private func band<Content:View>(_ title:String, _ note:String, @ViewBuilder _ control:()->Content) -> some View {
        HStack(spacing:12) {
            detail(title,note).layoutPriority(1)
            Spacer(minLength:1)
            control().fixedSize()
        }.frame(minHeight:63).padding(.vertical,4)
    }
    private func note(_ text:String, _ icon:String = "info.circle") -> some View {
        HStack(alignment:.firstTextBaseline,spacing:8) {
            Image(systemName:icon)
            Text(text).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
        }.font(.system(size:12)).foregroundStyle(.secondary).padding(.horizontal,4)
    }

    private var sampleScene: some View {
        GeometryReader { geo in
            ZStack {
                Image(nsImage:art((prefs.style==2 || (prefs.style==0 && scheme == .dark)) ? "Night" : "Meadow")).resizable().scaledToFill()
                    .frame(width:geo.size.width,height:geo.size.height,alignment:.bottom)
                VoicePill(meter:example,prefs:prefs).allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .environment(\.isEnabled,true)
                    .offset(y:prefs.page == .bubble ? (prefs.positionTop ? -31 : 31) : -4)
            }.frame(width:geo.size.width,height:geo.size.height)
        }.frame(height:136).clipShape(RoundedRectangle(cornerRadius:14))
            .accessibilityElement(children:.ignore).accessibilityLabel("Пример капсулы диктовки")
    }
    private var general: some View {
        Group {
            sampleScene
            group {
                band("Сочетание клавиш","Начать и закончить диктовку") {
                    Picker("Сочетание",selection:Binding(get:{prefs.chord},set:{prefs.onShortcut($0)})) {
                        ForEach(Chord.allCases,id:\.self){ chord in Text(chord.name).tag(chord) }
                    }.labelsHidden().frame(width:124)
                }
                Divider()
                band("Клавиша микрофона",prefs.enabled && !prefs.ax ? "Нужен доступ к управлению Mac" : !prefs.enabled ? "На совместимой клавиатуре Apple" : !prefs.micKeyRegistered ? "Клавиша не назначена" : "Клавиатур с назначением F18 · \(prefs.mappedKeyboards)") {
                    Toggle("Клавиша микрофона",isOn:Binding(get:{prefs.enabled},set:{prefs.onSwitch($0)})).labelsHidden().toggleStyle(.switch)
                }
            }
            if !prefs.shortcutError.isEmpty {
                note(prefs.shortcutError,"exclamationmark.triangle")
            } else if prefs.modelError || !prefs.permitsInput {
                Button {prefs.page = prefs.modelError ? .engine : .access} label: {
                    Label(prefs.modelError ? "Выбрать модель" : "Проверить разрешения",systemImage:"arrow.right.circle")
                }.buttonStyle(.plain).foregroundStyle(accent)
            } else {
                note("Поставьте курсор в поле и нажмите \(prefs.chord.name). Слова появятся по ходу речи. Нажмите ещё раз, чтобы закончить.","text.cursor")
            }
        }
    }
    private var bubble: some View {
        Group {
            sampleScene
            group {
                HStack {
                    Text("Расположение").fontWeight(.medium)
                    Spacer()
                    Picker("Расположение",selection:$prefs.positionTop) {
                        Text("Сверху").tag(true)
                        Text("Снизу").tag(false)
                    }.pickerStyle(.segmented).labelsHidden().frame(width:209)
                }.frame(height:56)
                Divider()
                HStack {
                    Text("Тема капсулы").fontWeight(.medium)
                    Spacer()
                    Picker("Тема",selection:$prefs.style) {
                        Text("Авто").tag(0)
                        Text("Светлая").tag(1)
                        Text("Графит").tag(2)
                    }.pickerStyle(.segmented).labelsHidden().frame(width:209)
                }.frame(height:56)
                Divider()
                HStack {
                    Text("Показывать таймер").fontWeight(.medium)
                    Spacer()
                    Toggle("Показывать таймер",isOn:$prefs.timerVisible).labelsHidden().toggleStyle(.switch)
                }.frame(height:56)
            }.onChange(of:prefs.positionTop){_,_ in prefs.saveStyle()}
                .onChange(of:prefs.style){_,_ in prefs.saveStyle()}
                .onChange(of:prefs.timerVisible){_,_ in prefs.saveStyle()}
            note("В режиме «Авто» капсула повторяет тему окна Lira.","eye")
        }
    }
    private func permission(_ title:String,_ explanation:String,_ allowed:Bool,_ index:Int) -> some View {
        band(title,explanation) {
            if allowed {
                Label("Разрешено",systemImage:"checkmark.circle.fill")
                    .font(.system(size:12,weight:.medium)).foregroundStyle(accent)
            } else {
                Button(index == 0 && prefs.mic != .notDetermined ? "Открыть" : "Разрешить"){prefs.onAccess(index)}
                    .accessibilityLabel("Настроить доступ. " + title)
            }
        }
    }
    private var permissions: some View {
        Group {
            Text("macOS").font(.system(size:13,weight:.semibold)).foregroundStyle(.secondary)
            group {
                permission("Микрофон","Слышать речь после запуска диктовки",prefs.mic == .authorized,0)
                Divider()
                permission("Управление Mac","Видеть поле и назначать клавишу микрофона",prefs.ax,1)
                Divider()
                permission("Ввод текста","Печатать в активном окне",prefs.sendKeys,2)
            }
            note("Если macOS просит подтвердить доступ, включите Lira в разделе «Конфиденциальность и безопасность». Вернувшись сюда, вы увидите новый статус.","lock")
            Button("Обновить статус"){prefs.refresh()}
        }
    }
}

struct ModelSettings: View {
    @ObservedObject var prefs: Preferences
    @ObservedObject var library: ModelLibrary
    let accent: Color
    let surface: Color
    var memory:Int {Int(ProcessInfo.processInfo.physicalMemory/1_073_741_824)}
    var tip:String {
        if library.failed || !library.message.isEmpty {return library.message}
        let suggested = memory <= 8 ? "Whisper Base" : "Parakeet v3"
        return "На Mac с \(memory) ГБ памяти начните с \(suggested). Новая модель включится после скачивания."
    }
    var body: some View {
        VStack(alignment:.leading,spacing:9) {
            HStack(spacing:9) {
                Image(systemName:library.failed ? "exclamationmark.triangle" : "cpu").foregroundStyle(accent)
                Text(tip).font(.system(size:12)).lineSpacing(1).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                if let p=library.percent {
                    ProgressView(value:Double(p), total:100).progressViewStyle(.linear).frame(width:105)
                    Text("\(p)%").monospacedDigit().font(.system(size:12))
                }
            }.frame(maxWidth:.infinity,minHeight:31,alignment:.leading).padding(.horizontal,3)
            VStack(spacing:0) {
                ForEach(library.catalog) { model in
                    if model.id != library.catalog.first?.id {Divider().padding(.horizontal,14)}
                    row(model)
                }
            }.background(surface,in:RoundedRectangle(cornerRadius:14))
                .overlay(RoundedRectangle(cornerRadius:14).strokeBorder(.primary.opacity(0.065)))
            HStack(spacing:10) {
                Text(prefs.lastMessage.isEmpty ? "Последняя фраза" : prefs.lastMessage)
                    .foregroundStyle(.secondary).font(.system(size:12)).lineLimit(1)
                Spacer(minLength:0)
                Button("Скопировать"){prefs.onCopy()}
                Button {prefs.onClear()} label: {Image(systemName:"trash")}.help("Забыть последнюю фразу").accessibilityLabel("Забыть фразу")
            }.disabled(!prefs.hasLast).controlSize(.small).padding(.horizontal,4).frame(height:29)
        }
    }

    private func row(_ model:SpeechModel) -> some View {
        let local=library.installed.contains(model.id)
        let active=library.current?.id == model.id
        return HStack(spacing:10) {
            Image(systemName:model.kind == 0 ? "waveform" : "waveform.badge.mic")
                .font(.system(size:15,weight:.medium)).foregroundStyle(active ? accent : .secondary)
                .frame(width:30,height:30).background((active ? accent : Color.secondary).opacity(0.09),in:RoundedRectangle(cornerRadius:8))
            VStack(alignment:.leading,spacing:2) {
                Text(model.name).font(.system(size:13,weight:.semibold))
                Text(model.detail).font(.system(size:11)).foregroundStyle(.secondary)
            }
            Spacer(minLength:1)
            Text(model.size).font(.system(size:12)).monospacedDigit().foregroundStyle(.secondary)
            HStack {
                if active {
                    Label("Активна",systemImage:"checkmark.circle.fill").foregroundStyle(accent).font(.system(size:12,weight:.semibold))
                } else if library.pending?.id == model.id {
                    if library.percent != nil {Button("Отменить"){library.cancel()}}
                    else {ProgressView().controlSize(.small)}
                } else {
                    Button {library.choose(model)} label: {
                        Label(local ? "Включить" : "Скачать",systemImage:local ? "play.fill" : "arrow.down.to.line")
                            .font(.system(size:12,weight:.medium)).frame(minWidth:82)
                    }.help(local ? "Использовать файлы на Mac" : "Скачать с Hugging Face и включить")
                        .accessibilityLabel((local ? "Включить " : "Скачать и включить ") + model.name)
                        .disabled(library.pending != nil)
                }
            }.frame(width:106)
        }.padding(.leading,14).padding(.trailing,10).frame(height:49)
    }
}
