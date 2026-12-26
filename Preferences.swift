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
    @Published var windowTheme = WindowTheme.light
    @Published var style = 0
    @Published var enabled = true
    @Published var chord = Chord.d
    @Published private(set) var liveTyping = false
    @Published var recording = false
    func chooseInput(_ live: Bool) {
        guard !recording else {return}
        liveTyping = live
        UserDefaults.standard.set(live, forKey:"liveTyping")
    }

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
        liveTyping = defaults.bool(forKey:"liveTyping")
        positionTop = defaults.bool(forKey:"top")
        timerVisible = !defaults.bool(forKey:"hideTime")
        windowTheme = WindowTheme(rawValue:defaults.string(forKey:"windowTheme") ?? "") ?? .light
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
    let guide = Bundle.main.url(forResource:"Guide",withExtension:"html")
    var usesMicKey: Bool {enabled && ax && micKeyRegistered}
    var keyNote: String {
        if !enabled {return "Для клавиатур Apple со значком микрофона на F5"}
        if !ax {return "Для F5 нужен доступ к управлению Mac"}
        if !micKeyRegistered {return "Микрофон на F5 не назначен"}
        return mappedKeyboards == 1 ? "Назначена для диктовки на клавиатуре Apple" : "Работает на нескольких клавиатурах Apple"
    }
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
        if !keyAvailable && !usesMicKey {return "Через меню"}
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

// MARK: - Settings

private struct PanelColors {
    let dark: Bool
    var text: Color {dark ? Color(rgb:0xF5F7FF) : Color(rgb:0x101823)}
    var note: Color {dark ? Color(rgb:0xB8C6D9) : Color(rgb:0x47566D)}
    var link: Color {dark ? Color(rgb:0x9CCEFF) : Color(rgb:0x1557A6)}
    var surface: Color {dark ? Color(rgb:0x202B3D).opacity(0.94) : Color.white.opacity(0.86)}
    var gloss: Color {Color.white.opacity(dark ? 0.13 : 0.62)}
    var edge: Color {Color.white.opacity(dark ? 0.09 : 0.70)}
    var selected: Color {Color(rgb:dark ? 0x9CCBFD : 0x92C6FF)}
    var ready: Color {Color(rgb:dark ? 0x74E2CE : 0x087A67)}
    var caution: Color {Color(rgb:dark ? 0xFFCA9F : 0x974200)}
    var stripes: [Color] {[0x82BCFF,0xC4A5FA,0xF6AF7C,0x7FCBC8].map(Color.init(rgb:))}
    var backdrop: [UInt32] {
        dark ? [0x232235,0x23273A,0x1B3448, 0x181D2B,0x142135,0x21395A, 0x101620,0x101B2C,0x141C2D]
             : [0xF4EFFC,0xE9EDFF,0xD6EEFF, 0xE5E8FF,0xD3E5FF,0xBFDEFF, 0xF1F4FF,0xEDF6FF,0xE0EEFF]
    }
    var spectrum: [UInt32] {
        dark ? [0x815341,0x544B70,0x65548B, 0x353853,0x234C70,0x345891, 0x243450,0x2F5186,0x336390]
             : [0xFFBE83,0xF6D6D1,0xC4B6F9, 0xE3DEDF,0xAAD8EE,0xB1BDF8, 0xABBFFB,0x83B9F7,0x9ED6FF]
    }
}

private struct Spectrum: View {
    let colors: [UInt32]
    var ribbed = true
    var body: some View {
        MeshGradient(width:3,height:3,points:[
            .init(0,0), .init(0.41,0), .init(1,0),
            .init(0,0.44), .init(0.50,0.40), .init(1,0.54),
            .init(0,1), .init(0.64,1), .init(1,1)
        ],colors:colors.map(Color.init(rgb:)))
        .overlay {
            if ribbed {
                Canvas { context,size in
                    let step: CGFloat = 12
                    let lens = Gradient(stops:[
                        .init(color:Color.white.opacity(0.32),location:0),
                        .init(color:Color.white.opacity(0.15),location:0.23),
                        .init(color:Color.white.opacity(0.01),location:0.54),
                        .init(color:Color(rgb:0x53498F).opacity(0.14),location:0.91),
                        .init(color:Color(rgb:0x413464).opacity(0.06),location:1)
                    ])
                    for i in 0...Int(size.width/step) {
                        let x = size.width - CGFloat(i + 1)*step
                        context.fill(Path(CGRect(x:x,y:0,width:step,height:size.height)),
                                     with:.linearGradient(lens,startPoint:CGPoint(x:x,y:0),endPoint:CGPoint(x:x+step,y:0)))
                    }
                }
                .mask(LinearGradient(stops:[.init(color:.clear,location:0.54),
                                             .init(color:.black,location:0.72),.init(color:.black,location:1)],
                                     startPoint:.leading,endPoint:.trailing))
            }
        }.accessibilityHidden(true)
    }
}

private struct PanelButton: ButtonStyle {
    let palette: PanelColors
    var filled = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration) -> some View {
        configuration.label
            .font(.system(size:13,weight:.medium))
            .foregroundStyle(filled ? ink : palette.text)
            .padding(.horizontal,13).frame(height:34)
            .background(filled ? palette.selected : palette.link.opacity(0.10),
                        in:RoundedRectangle(cornerRadius:11,style:.continuous))
            .opacity(!enabled ? 0.48 : configuration.isPressed ? 0.70 : 1)
    }
}

private struct PanelSwitch: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            Capsule()
                .fill(configuration.isOn ? Color(rgb:0x337FEE) : Color.secondary.opacity(0.30))
                .frame(width:40,height:24)
                .overlay {
                    Circle().fill(.white).shadow(color:.black.opacity(0.17),radius:1.6,y:1)
                        .frame(width:20,height:20)
                        .offset(x:configuration.isOn ? 8 : -8)
                }
                .animation(reduce ? nil : .easeInOut(duration:0.16),value:configuration.isOn)
                .opacity(enabled ? 1 : 0.5)
                .padding(.vertical,5).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn:configuration.$isOn) {configuration.label}.toggleStyle(.switch)
        }
    }
}

private struct SettingRow<Control: View>: View {
    let palette:PanelColors
    let tint:Int
    let title:String
    let detail:String
    @ViewBuilder var control: () -> Control
    var body: some View {
        HStack(spacing:12) {
            Capsule().fill(palette.stripes[tint]).frame(width:3,height:37)
            VStack(alignment:.leading,spacing:2) {
                Text(title).font(.system(size:16,weight:.medium)).tracking(-0.4)
                Text(detail).font(.system(size:12.5)).foregroundStyle(palette.note)
                    .fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:0)
            control().fixedSize()
        }
        .padding(.leading,11).padding(.trailing,16)
        .frame(maxWidth:.infinity,minHeight:62,alignment:.leading)
        .background(palette.surface,in:RoundedRectangle(cornerRadius:20,style:.continuous))
    }
}

struct PreferencesView: View {
    static let size = NSSize(width:840,height:584)
    @ObservedObject var prefs: Preferences
    @Environment(\.colorScheme) private var scheme
    @StateObject private var example = Meter.sample()
    private var p:PanelColors {PanelColors(dark:scheme == .dark)}
    private var needsModel:Bool {prefs.modelError || !prefs.modelLoaded}

    var body: some View {
        VStack(spacing:17) {
            navigation
            Group {
                switch prefs.page {
                case .general: general
                case .bubble: capsulePage
                case .access: accessPage
                case .engine: ModelSettings(library:prefs.models,p:p)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        }
        .padding(.horizontal,24).padding(.top,35).padding(.bottom,19)
        .frame(width:Self.size.width,height:Self.size.height)
        .background(Spectrum(colors:p.backdrop,ribbed:false))
        .foregroundStyle(p.text).font(.system(size:14))
        .tint(Color(rgb:0x3487EE))
        .ignoresSafeArea()
    }

    private var navigation:some View {
        HStack(spacing:10) {
            HStack(spacing:7) {
                Image(nsImage:art("Face")).renderingMode(.template).resizable().interpolation(.none)
                    .frame(width:24,height:25).foregroundStyle(p.text).accessibilityHidden(true)
                Text("Lira").font(.system(size:24,weight:.semibold)).tracking(-1.1)
            }.padding(.leading,4)
            Spacer(minLength:0)
            HStack(spacing:2) {
                ForEach(Page.allCases,id:\.self) { item in
                    let selected = prefs.page == item
                    let warning = (item == .access && !prefs.permitsInput) || (item == .engine && prefs.modelError)
                    Button {prefs.page=item} label: {
                        HStack(spacing:7) {
                            Image(systemName:item.symbol).font(.system(size:15,weight:.medium))
                                .frame(width:18,height:20)
                                .overlay(alignment:.topTrailing) {
                                    if warning {Circle().fill(p.caution).frame(width:7,height:7).offset(x:3,y:-2)}
                                }
                            Text(item.rawValue).font(.system(size:13.5,weight:.medium))
                        }.fixedSize().padding(.horizontal,13).frame(height:36)
                            .foregroundStyle(selected ? ink : p.text)
                            .background(selected ? p.selected : Color.clear,in:Capsule())
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                        .accessibilityLabel(item.rawValue + (warning ? ", требуется настройка" : ""))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.padding(4).background(p.gloss,in:Capsule()).overlay(Capsule().strokeBorder(p.edge))
                .accessibilityElement(children:.contain).accessibilityLabel("Раздел настроек")
            Spacer(minLength:0)
            HStack(spacing:2) {
                ForEach(WindowTheme.allCases,id:\.self) { theme in
                    let selected = prefs.windowTheme == theme
                    Button {prefs.chooseTheme(theme)} label: {
                        Image(systemName:theme.symbol).font(.system(size:14,weight:.medium))
                            .frame(width:33,height:28)
                            .foregroundStyle(selected ? p.text : p.note)
                            .background(selected ? p.surface : Color.clear,in:Capsule())
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).help(theme.name).accessibilityLabel(theme.name)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }.padding(3).background(p.gloss,in:Capsule())
                .accessibilityElement(children:.contain).accessibilityLabel("Тема окна")
            if let url=prefs.guide {
                Button {NSWorkspace.shared.open(url)} label: {
                    Image(systemName:"questionmark").font(.system(size:17,weight:.medium))
                        .frame(width:34,height:34).background(p.gloss,in:Circle())
                }.help("Как пользоваться Lira").accessibilityLabel("Открыть справку").buttonStyle(.plain)
            }
        }.frame(height:44)
    }

    @ViewBuilder private var status:some View {
        let attention = needsModel || !prefs.permitsInput
        let label = HStack(spacing:7) {
            Circle().fill(attention ? p.caution : p.ready).frame(width:7,height:7)
            Text(prefs.state)
            if attention { Image(systemName:"arrow.up.right").font(.system(size:10,weight:.semibold)) }
        }.font(.system(size:13,weight:.medium)).padding(.horizontal,13).frame(height:34)
            .background(p.gloss,in:Capsule())
        if attention {
            Button {prefs.page = needsModel ? .engine : .access} label: {label}
                .buttonStyle(.plain).help(needsModel ? "Перейти к моделям" : "Проверить разрешения")
        } else {label}
    }

    private var general:some View {
        VStack(spacing:8) {
            instructions.padding(.bottom,5)
            SettingRow(palette:p,tint:0,title:"Клавиша микрофона на F5",detail:prefs.keyNote) {
                Toggle("Клавиша микрофона на F5",isOn:Binding(get:{prefs.enabled},set:{prefs.onSwitch($0)}))
                    .labelsHidden().toggleStyle(PanelSwitch()).disabled(prefs.recording)
            }
            SettingRow(palette:p,tint:1,title:"Сочетание клавиш",detail:prefs.shortcutError.isEmpty ? "Работает независимо от F5" : prefs.shortcutError) {
                Menu {
                    Picker("Сочетание клавиш",selection:Binding(get:{prefs.chord},set:{prefs.onShortcut($0)})) {
                        ForEach(Chord.allCases,id:\.self){ chord in Text(chord.name).tag(chord) }
                    }.pickerStyle(.inline)
                } label: {
                    HStack(spacing:7) {
                        Text("Control + Option + " + prefs.chord.rawValue)
                        Image(systemName:"chevron.up.chevron.down").font(.system(size:10,weight:.medium))
                    }.padding(.horizontal,11).frame(height:33).background(p.link.opacity(0.09),in:Capsule())
                }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).disabled(prefs.recording)
                    .accessibilityLabel("Сочетание клавиш, " + prefs.chord.name)
            }
            SettingRow(palette:p,tint:2,title:"Живая печать",detail:prefs.liveTyping ? "Слова появляются в поле по ходу речи" : "Lira вставляет всю фразу после остановки") {
                Toggle("Живая печать",isOn:Binding(get:{prefs.liveTyping},set:{prefs.chooseInput($0)}))
                    .labelsHidden().toggleStyle(PanelSwitch()).disabled(prefs.recording)
            }
            Button {prefs.page = .engine} label: {
                SettingRow(palette:p,tint:3,title:"Модель распознавания",detail:"Речь обрабатывается на этом Mac") {
                    Text(prefs.modelError ? "Выбрать" : prefs.models.current?.name ?? "Выбрать").fontWeight(.medium)
                    Image(systemName:"chevron.right").foregroundStyle(p.note).padding(.horizontal,7)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            HStack {
                status
                Spacer()
                if prefs.hasLast || !prefs.lastMessage.isEmpty {lastPhrase.fixedSize()}
            }.padding(.top,3)
        }
    }

    private var instructions:some View {
        let mic = prefs.usesMicKey
        let key = mic ? "F5" : prefs.chord.name
        let hasKey = prefs.keyAvailable || mic
        let setup = needsModel || !prefs.permitsInput
        let title = needsModel ? (prefs.modelError ? "Выберите модель" : "Загружаем модель") :
            !prefs.permitsInput ? "Настройте доступ" : mic ? "Зажмите F5 и говорите" : hasKey ? "Удерживайте сочетание клавиш" : "Диктовка из меню"
        let line = needsModel ? "Для распознавания речи нужна модель на этом Mac." :
            !prefs.permitsInput ? "Проверьте разрешения, чтобы начать диктовку." :
            hasKey ? (prefs.liveTyping ? "Слова появятся в поле по ходу речи. Отпустите клавишу в конце." :
                "Отпустите клавишу, и Lira вставит фразу в выбранное поле.") :
            "В меню Lira нажмите «Начать диктовку», а в конце выберите «Завершить диктовку»."
        return HStack(spacing:12) {
            VStack(alignment:.leading,spacing:6) {
                Text(title).font(.system(size:31,weight:.medium)).tracking(-1.25)
                Text(line).fixedSize(horizontal:false,vertical:true)
                if setup {
                    Button {prefs.page=needsModel ? .engine : .access} label: {
                        Label(needsModel ? "Модели" : "Разрешения",systemImage:"arrow.up.right")
                    }.buttonStyle(PanelButton(palette:p,filled:true))
                } else if hasKey {
                    Text("Чтобы не держать клавишу, нажмите один раз в начале и ещё раз в конце.")
                        .font(.system(size:13))
                }
            }
            Spacer(minLength:0)
            if setup {
                Image(systemName:needsModel ? "cpu" : "lock.shield")
                    .font(.system(size:53,weight:.light)).frame(width:94).accessibilityHidden(true)
            } else if hasKey {
                keycap(key,mic:mic)
            }
        }
        .padding(.leading,25).padding(.trailing,43).frame(maxWidth:.infinity,minHeight:140,maxHeight:.infinity)
        .background(Spectrum(colors:p.spectrum))
        .clipShape(RoundedRectangle(cornerRadius:26,style:.continuous))
    }

    private func keycap(_ key:String,mic:Bool) -> some View {
        let corner = RoundedRectangle(cornerRadius:22,style:.continuous)
        return Group {
            if mic {
                Image(systemName:"mic").font(.system(size:34,weight:.medium))
                    .frame(width:94,height:88)
                    .overlay(alignment:.bottomTrailing) {
                        Text(key).font(.system(size:14,weight:.medium)).padding(.trailing,12).padding(.bottom,8)
                    }
            } else {
                Text(key).font(.system(size:24,weight:.medium)).padding(.horizontal,16).frame(height:66)
            }
        }
        .foregroundStyle(Color(rgb:0x1557A6))
        .background(LinearGradient(colors:[.white,Color(rgb:0xF5F9FF)],startPoint:.top,endPoint:.bottom),in:corner)
        .overlay(corner.strokeBorder(Color.white,lineWidth:2))
        .background(corner.fill(Color(rgb:0xCCDBF1)).offset(y:5))
        .shadow(color:Color(rgb:0x1C4073).opacity(0.25),radius:9,y:8)
        .accessibilityElement(children:.ignore).accessibilityLabel(mic ? "Клавиша микрофона F5" : key)
    }

    private var lastPhrase:some View {
        HStack(spacing:9) {
            Text(prefs.lastMessage.isEmpty ? "Последняя фраза" : prefs.lastMessage)
                .font(.system(size:12.5)).foregroundStyle(p.note)
            Spacer(minLength:0)
            if prefs.hasLast {
                Button("Скопировать"){prefs.onCopy()}.buttonStyle(PanelButton(palette:p))
                Button {prefs.onClear()} label: {
                    Image(systemName:"trash").frame(width:31,height:32).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Забыть последнюю фразу").accessibilityLabel("Забыть последнюю фразу")
            }
        }.padding(.horizontal,5)
    }

    private func segments<Value:Hashable>(_ label:String,_ choices:[(Value,String)],_ binding:Binding<Value>) -> some View {
        HStack(spacing:2) {
            ForEach(choices,id:\.0) { choice in
                let selected = binding.wrappedValue == choice.0
                Button {binding.wrappedValue = choice.0} label: {
                    Text(choice.1).font(.system(size:13,weight:.medium))
                        .frame(maxWidth:.infinity,minHeight:29)
                        .foregroundStyle(selected ? ink : p.text)
                        .background(selected ? p.selected : Color.clear,in:Capsule())
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                 .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.padding(3).background(p.link.opacity(0.08),in:Capsule())
            .accessibilityElement(children:.contain).accessibilityLabel(label)
    }

    private var capsulePage:some View {
        VStack(spacing:10) {
            ZStack {
                Spectrum(colors:p.spectrum)
                VoicePill(meter:example,prefs:prefs)
                    .allowsHitTesting(false).accessibilityHidden(true)
                    .offset(y:prefs.positionTop ? -41 : 41)
            }
            .clipShape(RoundedRectangle(cornerRadius:28,style:.continuous))
            .accessibilityElement(children:.ignore).accessibilityLabel("Предпросмотр капсулы")
            SettingRow(palette:p,tint:0,title:"Положение",detail:"На экране Mac") {
                segments("Положение",[(true,"Сверху"),(false,"Снизу")],$prefs.positionTop).frame(width:161)
            }
            SettingRow(palette:p,tint:1,title:"Таймер",detail:"Показывать время записи") {
                Toggle("Показывать таймер",isOn:$prefs.timerVisible).labelsHidden().toggleStyle(PanelSwitch())
            }
            SettingRow(palette:p,tint:2,title:"Тема капсулы",detail:"В режиме «Авто» цвет зависит от темы окна Lira.") {
                segments("Тема капсулы",[(0,"Авто"),(1,"Светлая"),(2,"Графит")],$prefs.style).frame(width:253)
            }
            HStack(spacing:18) {
                Label(prefs.liveTyping ? "Завершить ввод" : "Сохранить в Lira без вставки",systemImage:"checkmark")
                Label(prefs.liveTyping ? "Отменить остаток" : "Отменить диктовку",systemImage:"xmark")
            }.font(.system(size:13)).foregroundStyle(p.note).frame(height:23)
        }
        .onChange(of:prefs.positionTop){_,_ in prefs.saveStyle()}
        .onChange(of:prefs.style){_,_ in prefs.saveStyle()}
        .onChange(of:prefs.timerVisible){_,_ in prefs.saveStyle()}
    }

    private func permission(_ title:String,_ explanation:String,_ allowed:Bool,_ index:Int) -> some View {
        SettingRow(palette:p,tint:index,title:title,detail:explanation) {
            if allowed {
                Image(systemName:"checkmark.circle.fill").font(.system(size:23))
                    .foregroundStyle(p.ready).accessibilityLabel("Разрешено")
            } else {
                Button(index == 0 && prefs.mic != .notDetermined ? "Открыть" : "Разрешить"){prefs.onAccess(index)}
                    .buttonStyle(PanelButton(palette:p))
                    .accessibilityLabel("Настроить доступ. " + title)
            }
        }
    }

    private var accessPage:some View {
        VStack(alignment:.leading,spacing:11) {
            HStack(spacing:20) {
                VStack(alignment:.leading,spacing:8) {
                    Text(prefs.permitsInput ? "Всё настроено" : "Разрешите доступ")
                        .font(.system(size:31,weight:.medium)).tracking(-1.15)
                    Text("Lira распознаёт речь на Mac. Микрофон включается по вашему запросу.")
                }
                Spacer()
                Text("\(3-prefs.missing)/3").font(.system(size:56,weight:.light)).tracking(-2)
                    .accessibilityLabel("Получено разрешений \(3-prefs.missing) из трёх")
            }.padding(.leading,25).padding(.trailing,43)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(Spectrum(colors:p.spectrum))
                .clipShape(RoundedRectangle(cornerRadius:26,style:.continuous))
            permission("Микрофон","Записывать голос во время диктовки",prefs.mic == .authorized,0)
            permission("Управление Mac","Находить поле ввода и назначать клавишу микрофона",prefs.ax,1)
            permission("Ввод текста","Вставлять фразу в выбранное поле",prefs.sendKeys,2)
            HStack {
                Text("Изменить доступ можно в настройках Mac в разделе «Конфиденциальность и безопасность».")
                    .font(.system(size:13)).lineSpacing(2).foregroundStyle(p.note)
                Spacer(minLength:16)
                Button {prefs.refresh()} label: {
                    Label("Обновить статус",systemImage:"arrow.clockwise")
                }.buttonStyle(PanelButton(palette:p))
            }.padding(.horizontal,7).padding(.top,4)
        }
    }
}

private struct ModelSettings: View {
    @ObservedObject var library: ModelLibrary
    let p:PanelColors
    private var memory:Int {Int(ProcessInfo.processInfo.physicalMemory/1_073_741_824)}
    private var tip:String {
        if !library.message.isEmpty {return library.message}
        let suggested = memory <= 8 ? "Whisper Base" : "Parakeet v3"
        return library.current == nil ? "Для Mac с \(memory) ГБ памяти подойдёт \(suggested)." :
           "Модели работают на Mac. После загрузки Lira переключится на выбранную модель."
    }
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:10) {
                Image(systemName:library.failed ? "exclamationmark.triangle" : "internaldrive")
                Text(tip).font(.system(size:13)).fixedSize(horizontal:false,vertical:true)
                if let progress=library.percent {
                    Spacer()
                    ProgressView(value:Double(progress),total:100).progressViewStyle(.linear).frame(width:112)
                    Text("\(progress)%").monospacedDigit()
                }
            }.foregroundStyle(library.failed ? p.caution : p.note)
                .frame(minHeight:30).padding(.horizontal,6)
            ViewThatFits(in:.vertical) {
                cards
                ScrollView {cards}
            }
        }
    }

    private var cards: some View {
        Grid(horizontalSpacing:12,verticalSpacing:12) {
            ForEach(0..<((library.catalog.count+1)/2),id:\.self) { i in
                GridRow {
                    row(library.catalog[2*i])
                    if 2*i+1 < library.catalog.count {row(library.catalog[2*i+1])}
                }
            }
        }
    }

    private func row(_ model:SpeechModel) -> some View {
        let local = library.installed.contains(model.id)
        let active = library.current?.id == model.id
        return VStack(alignment:.leading,spacing:9) {
            HStack(spacing:10) {
                Text(model.name).font(.system(size:20,weight:.medium)).tracking(-0.65)
                Spacer()
                Text(model.size).font(.system(size:13)).foregroundStyle(p.note)
            }
            Text(model.detail).font(.system(size:13)).foregroundStyle(p.note)
            Spacer(minLength:0)
            HStack(spacing:8) {
                if active {
                    Label("Выбрана",systemImage:"checkmark.circle.fill")
                        .font(.system(size:14,weight:.medium))
                } else if library.pending?.id == model.id {
                    if library.percent != nil {
                        Button("Отменить загрузку"){library.cancel()}.buttonStyle(PanelButton(palette:p))
                    } else {ProgressView().controlSize(.small)}
                } else {
                    Button {library.choose(model)} label: {
                        Label(local ? "Включить" : "Скачать",systemImage:local ? "checkmark" : "arrow.down.to.line")
                    }.buttonStyle(PanelButton(palette:p))
                        .help(local ? "Использовать файлы на Mac" : "Скачать с Hugging Face и включить")
                        .accessibilityLabel((local ? "Включить " : "Скачать и включить ") + model.name)
                        .disabled(library.pending != nil)
                }
                Spacer()
                if local {Text("На Mac").font(.system(size:12.5)).foregroundStyle(active ? p.text : p.note)}
            }.frame(height:34)
        }.padding(.horizontal,18).padding(.vertical,16).frame(height:124)
            .background {
                if active {Spectrum(colors:p.spectrum)}
                else {p.surface}
            }.clipShape(RoundedRectangle(cornerRadius:22,style:.continuous))
    }
}
