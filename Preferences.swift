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
    @Published var look = 2
    @Published var simple = false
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
        let savedLook = defaults.object(forKey:"uguLook") as? Int ?? 2
        look = [0,2,3,4].contains(savedLook) ? savedLook : 2
        simple = defaults.bool(forKey:"uguSimple")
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
        defaults.set(look,forKey:"uguLook")
        defaults.set(simple,forKey:"uguSimple")
    }
}

private extension Color {
    init(rgb value: UInt32) {
        self.init(.sRGB,red:Double(value >> 16)/255, green:Double((value >> 8) & 255)/255, blue:Double(value & 255)/255)
    }
}
private let ink = Color(rgb:0x0F1B3D)
private let sky = Color(rgb:0x9CC7FF)
private let blue = Color(rgb:0x1F5BE0)
private let liveLight = Color(rgb:0xFF7869)

func art(_ file: String) -> NSImage {
    if let url = Bundle.main.url(forResource:file,withExtension:"png"),
       let image = NSImage(contentsOf:url) {return image}
    return NSImage(size:NSSize(width:16,height:16))
}

private struct Signal: View, Animatable {
    let kind: Int
    let dark: Bool
    let simple: Bool
    var power: CGFloat
    var phase: CGFloat
    var animatableData: AnimatablePair<CGFloat,CGFloat> {
        get { .init(power,phase) }
        set {power = newValue.first; phase = newValue.second}
    }
    var body: some View {
        let c = dark ? sky : blue
        let a = dark ? Color.white : ink
        let h = power
        let t = phase
        return ZStack {
            Canvas { ctx, size in
                let w=size.width, mid=size.height/2
                func bead(_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ color:Color) {
                    let r=CGRect(x:x-radius,y:y-radius,width:radius*2,height:radius*2)
                    ctx.fill(Path(ellipseIn:r),with:.color(color))
                }
                func bar(_ x:CGFloat,_ height:CGFloat,_ thickness:CGFloat,_ color:Color) {
                    let r=CGRect(x:x-thickness/2,y:mid-height/2,width:thickness,height:height)
                    ctx.fill(Path(roundedRect:r,cornerRadius:thickness/2),with:.color(color))
                }
                switch kind {
                case 2:
                    for side:CGFloat in [-1,1] {
                        for i in 0..<4 {
                            let k=CGFloat(i),x=w/2+side*(28+k*7)
                            let pulse=simple ? 1 : 0.67+0.33*cos(t*2-k)
                            bar(x,3+(16-4*k)*h*pulse,4,c.opacity(1-Double(i)*0.16))
                        }
                    }
                case 3:
                    for j in 0..<3 {
                        let y=mid+CGFloat(j-1)*7
                        let progress=simple ? 0.5 : 0.5+0.41*sin(t+CGFloat(j)*1.8)
                        var line=Path()
                        line.move(to:CGPoint(x:6,y:y)); line.addLine(to:CGPoint(x:w-6,y:y))
                        ctx.stroke(line,with:.color(c.opacity(0.26)),lineWidth:1)
                        if !simple {
                            for i in 1...8 {
                                let d=CGFloat(i)
                                let tail=0.5+0.41*sin(t+CGFloat(j)*1.8-d*0.055)
                                bead(w*tail,y,2.4-d*0.23,c.opacity(0.36))
                            }
                        }
                        bead(w*progress,y,1.8+2.2*h,j==1 ? a : c)
                    }
                case 4:
                    for j in 0..<7 {
                        let k=CGFloat(j)
                        let pulse=simple ? 0.7 : 0.56+0.44*cos(t*1.6-k*1.1)
                        let r=2+(1+4*h)*pulse
                        let x=w*(k+0.5)/7
                        let y=mid+(simple ? 0 : sin(t*1.7+k)*4*h)
                        bead(x,y,r+1,c.opacity(0.20))
                        bead(x,y,r,c)
                        if !simple {bead(x-r*0.29,y-r*0.34,r*0.29,.white.opacity(0.8))}
                    }
                default:
                    let count=simple ? 9 : 17
                    for j in 0..<count {
                        let u=CGFloat(j)/CGFloat(count-1)
                        let v=simple ? 1 : 0.62+0.38*sin(t*2+u*19)
                        let peak=(4+19*h)*sin(.pi*u)*v
                        bar(2+u*(w-4),2.6+peak, simple ? 3.2 : 2.6,a)
                    }
                }
            }
            if kind==2 {
                Listener(width:38).offset(x:-4)
                    .rotationEffect(.degrees(simple ? 0 : Double(sin(t)*h*8)))
                    .scaleEffect(simple ? 1 : 1+0.09*h)
            }
        }.accessibilityHidden(true)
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

    @Environment(\.accessibilityReduceTransparency) var solid
    private var quiet: Bool {prefs.simple || reduce}
    private var strength: CGFloat {
        if meter.reconnecting {return 0}
        let peak = meter.bars.suffix(3).max() ?? 3
        return min(1,max(0,(peak-3)/22))
    }
    private var signal: some View {
        Signal(kind:prefs.look,dark:dark,simple:quiet,power:strength,phase:quiet ? 0 : meter.phase)
            .frame(height:24)
            .animation(quiet ? nil : .linear(duration:0.09),value:meter.phase)
    }
    private var glass: some View {
        let shell = RoundedRectangle(cornerRadius:27,style:.continuous)
        let tint = [0xC5E7FF,0xCAC8FF,0xDAEAFF,0x92D6FA,0x98ECEB] as [UInt32]
        let top = dark ? Color(rgb:0x112544) : Color.white
        let base = Color(rgb:tint[prefs.look])
        let drift = quiet || !meter.text.isEmpty ? 0.45 : 0.5+0.35*sin(meter.phase*0.52)
        return shell.fill(.ultraThinMaterial)
            .overlay(shell.fill(top.opacity(solid ? 1 : dark ? 0.79 : 0.61)))
            .overlay(shell.fill(LinearGradient(colors:[base.opacity(dark ? 0.11 : 0.47),.clear,base.opacity(dark ? 0.10 : 0.42)],startPoint:.topLeading,endPoint:.bottomTrailing)))
            .overlay {
                if !quiet && !solid {
                    shell.fill(RadialGradient(colors:[accent.opacity(0.09+0.15*strength),.clear],center:UnitPoint(x:drift,y:1.2),startRadius:0,endRadius:96))
                }
            }
            .overlay(shell.strokeBorder(LinearGradient(colors:[.white.opacity(0.93),.white.opacity(0.18),.white.opacity(0.6)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1.15))
            .shadow(color:ink.opacity(0.19),radius:7,y:3)
    }

    private var clock: some View {
        HStack(spacing:5) {
            Circle().fill(meter.reconnecting ? accent : liveLight).frame(width:6,height:6)
                .overlay(Circle().strokeBorder(ink.opacity(dark ? 0 : 0.35),lineWidth:1))
                .accessibilityLabel(meter.reconnecting ? "Нет сигнала" : "Запись")
            if prefs.timerVisible {
                Text(String(format:"%d:%02d",meter.seconds/60,meter.seconds%60))
                    .font(.system(size:12,weight:.medium,design:.rounded)).monospacedDigit()
                    .contentTransition(quiet ? .identity : .numericText())
                    .animation(quiet ? nil : .easeOut(duration:0.18),value:meter.seconds)
            }
        }.foregroundStyle(foreground.opacity(0.82))
    }

    var body: some View {
        let expanded = meter.text.isEmpty && !meter.notice.isEmpty
        HStack(spacing:10) {
            if meter.text.isEmpty {
                Button(action:meter.cancel) {
                    Image(systemName:"xmark").font(.system(size:12,weight:.semibold))
                        .foregroundStyle(dark ? ink : Color.white)
                        .frame(width:34,height:34).background(dark ? Color.white : ink,in:Circle())
                }.help(meter.deferred ? "Отменить диктовку" : "Отменить остаток")
                    .accessibilityLabel("Отменить диктовку")

                if expanded {
                    VStack(alignment:.leading,spacing:0) {
                        signal
                        Text(verbatim:meter.notice).font(.system(size:15,weight:.medium))
                            .lineLimit(2).lineSpacing(3).truncationMode(.head)
                            .multilineTextAlignment(.leading)
                            .frame(width:292,height:44,alignment:.leading)
                    }.padding(.leading,8)
                } else {
                    signal.frame(width:prefs.look == 2 ? 110 : 96)
                }
                if prefs.timerVisible || meter.reconnecting {clock.frame(width:prefs.timerVisible ? 55 : 9)}
                Group {
                    let label = meter.deferred ? "Сохранить в Угу без вставки" : "Завершить диктовку"
                    Button(action:meter.stop) {
                        Image(systemName:"checkmark").font(.system(size:14,weight:.bold))
                            .foregroundStyle(ink)
                            .frame(width:34,height:34).background(sky.opacity(0.87),in:Circle())
                    }.help(label).accessibilityLabel(label)
                }
            } else {
                if meter.text == "Завершаю…" {
                    Image(systemName:"waveform").foregroundStyle(accent)
                        .symbolEffect(.variableColor.iterative.reversing,isActive:!reduce)
                        .padding(.leading,8)
                } else {
                    Listener(width:33).padding(.leading,2)
                }
                Text(meter.text).lineLimit(2).fixedSize(horizontal:false,vertical:true)
                    .padding(.trailing,8)
            }
        }
        .buttonStyle(.plain).foregroundStyle(foreground).font(.system(size:13,weight:.medium))
        .padding(.horizontal,11).frame(height:expanded ? 82 : 54)
        .background(glass)
        .environment(\.colorScheme, dark ? .dark : .light)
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
    var text: Color {dark ? Color(rgb:0xF5F7FF) : Color(rgb:0x0F1B3D)}
    var note: Color {dark ? Color(rgb:0xB8C6D9) : Color(rgb:0x475878)}
    var link: Color {dark ? Color(rgb:0x9CCEFF) : Color(rgb:0x1F5BE0)}
    var surface: Color {dark ? Color(rgb:0x16294B).opacity(0.94) : Color.white.opacity(0.86)}
    var gloss: Color {Color.white.opacity(dark ? 0.13 : 0.62)}
    var edge: Color {Color.white.opacity(dark ? 0.09 : 0.70)}
    var selected: Color {Color(rgb:dark ? 0x9CCBFD : 0xBAD7FF)}
    var ready: Color {Color(rgb:dark ? 0x74E2CE : 0x087A67)}
    var caution: Color {Color(rgb:dark ? 0xFFCA9F : 0x974200)}
    var backdrop: [UInt32] {
        dark ? [0x101932,0x132344,0x1B3861, 0x0C1731,0x152543,0x152E52, 0x091327,0x0E1B36,0x12213C]
             : [0xF9FBFF,0xF2F7FF,0xD6E8FF, 0xEAF3FF,0xDFECFF,0xC6DFFF, 0xF4F9FF,0xECF4FF,0xDAEAFF]
    }
    var spectrum: [UInt32] {
        dark ? [0x1D3258,0x223F77,0x2963C7, 0x1B2F54,0x244783,0x3672DA, 0x142853,0x203E83,0x2858A6]
             : [0xF7FBFF,0xE6F2FF,0x9CC4FF, 0xE5F0FF,0xCEE4FF,0x6FA8FF, 0xC7DEFF,0xAECFFF,0x83B4FF]
    }
}

private struct Listener:View {
    private static let image = art("Brand")
    var width:CGFloat
    var body:some View {
        Image(nsImage:Self.image).resizable().interpolation(.high)
            .frame(width:width,height:width*5/6).accessibilityHidden(true)
    }
}

private extension Font {
    static func onest(_ size:CGFloat, _ weight:Weight = .regular) -> Font {
        .custom("Onest-Regular",fixedSize:size).weight(weight)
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
                .fill(configuration.isOn ? Color(rgb:0x1F5BE0) : Color.secondary.opacity(0.30))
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
    let symbol:String
    let title:String
    let detail:String
    @ViewBuilder var control: () -> Control
    var body: some View {
        HStack(spacing:12) {
            Image(systemName:symbol).font(.system(size:16,weight:.medium))
                .foregroundStyle(palette.link).frame(width:36,height:36)
                .background(palette.link.opacity(0.09),in:RoundedRectangle(cornerRadius:12))
                .accessibilityHidden(true)
            VStack(alignment:.leading,spacing:2) {
                Text(title).font(.onest(16,.semibold)).tracking(-0.4)
                Text(detail).font(.onest(12.5)).foregroundStyle(palette.note)
                    .fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:0)
            control().fixedSize()
        }
        .padding(.leading,11).padding(.trailing,16)
        .frame(maxWidth:.infinity,minHeight:62,alignment:.leading)
        .background(palette.surface,in:RoundedRectangle(cornerRadius:19,style:.continuous))
        .overlay(RoundedRectangle(cornerRadius:19,style:.continuous).strokeBorder(palette.edge))
    }
}

struct PreferencesView: View {
    static let size = NSSize(width:840,height:584)
    @ObservedObject var prefs: Preferences
    @Environment(\.colorScheme) private var scheme
    @StateObject private var example = Meter.sample()
    @State private var previewVisible = true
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
        .foregroundStyle(p.text).font(.onest(14))
        .tint(Color(rgb:0x1F5BE0))
        .ignoresSafeArea()
    }

    private var navigation:some View {
        HStack(spacing:10) {
            Listener(width:40).accessibilityHidden(true)
            Image(nsImage:art("Word")).renderingMode(.template).resizable().interpolation(.high)
                .frame(width:53,height:30).foregroundStyle(p.text).padding(.leading,4)
                .accessibilityLabel("Угу")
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
                            Text(item.rawValue).font(.onest(13.5,.medium))
                        }.fixedSize().padding(.horizontal,10).frame(height:36)
                            .foregroundStyle(selected ? .white : p.text)
                            .background(selected ? blue : Color.clear,in:Capsule())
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
                }.help("Как пользоваться Угу").accessibilityLabel("Открыть справку").buttonStyle(.plain)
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
            SettingRow(palette:p,symbol:"mic",title:"Клавиша микрофона на F5",detail:prefs.keyNote) {
                Toggle("Клавиша микрофона на F5",isOn:Binding(get:{prefs.enabled},set:{prefs.onSwitch($0)}))
                    .labelsHidden().toggleStyle(PanelSwitch()).disabled(prefs.recording)
            }
            SettingRow(palette:p,symbol:"keyboard",title:"Сочетание клавиш",detail:prefs.shortcutError.isEmpty ? "Работает независимо от F5" : prefs.shortcutError) {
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
            SettingRow(palette:p,symbol:"text.cursor",title:"Живая печать",detail:prefs.liveTyping ? "Слова появляются в поле по ходу речи" : "Угу вставляет всю фразу после остановки") {
                Toggle("Живая печать",isOn:Binding(get:{prefs.liveTyping},set:{prefs.chooseInput($0)}))
                    .labelsHidden().toggleStyle(PanelSwitch()).disabled(prefs.recording)
            }
            Button {prefs.page = .engine} label: {
                SettingRow(palette:p,symbol:"cpu",title:"Модель распознавания",detail:"Речь обрабатывается на этом Mac") {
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
                "Отпустите клавишу, и Угу вставит фразу в выбранное поле.") :
            "В меню Угу нажмите «Начать диктовку», а в конце выберите «Завершить диктовку»."
        return HStack(spacing:12) {
            VStack(alignment:.leading,spacing:6) {
                Text(title).font(.onest(31,.bold)).tracking(-1.0)
                Text(line).fixedSize(horizontal:false,vertical:true)
                if setup {
                    Button {prefs.page=needsModel ? .engine : .access} label: {
                        Label(needsModel ? "Модели" : "Разрешения",systemImage:"arrow.up.right")
                    }.buttonStyle(PanelButton(palette:p,filled:true))
                } else if hasKey {
                    Text("Чтобы не держать клавишу, нажмите один раз в начале и ещё раз в конце.")
                        .font(.onest(13))
                }
            }
            Spacer(minLength:0)
            HStack(spacing:18) {
                Listener(width:122).rotationEffect(.degrees(-7))
                    .shadow(color:blue.opacity(0.20),radius:9,y:9)
                if !setup && hasKey {keycap(key,mic:mic)}
            }
        }
        .padding(.leading,25).padding(.trailing,30).frame(maxWidth:.infinity,minHeight:140,maxHeight:.infinity)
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
        .foregroundStyle(Color(rgb:0x1F5BE0))
        .background(LinearGradient(colors:[.white,Color(rgb:0xF5F9FF)],startPoint:.top,endPoint:.bottom),in:corner)
        .overlay(corner.strokeBorder(Color.white,lineWidth:2))
        .background(corner.fill(Color(rgb:0xCCDBF1)).offset(y:5))
        .shadow(color:Color(rgb:0x1C4073).opacity(0.25),radius:9,y:8)
        .accessibilityElement(children:.ignore).accessibilityLabel(mic ? "Клавиша микрофона F5" : key)
    }

    private var lastPhrase:some View {
        HStack(spacing:9) {
            Text(prefs.lastMessage.isEmpty ? "Последняя фраза" : prefs.lastMessage)
                .font(.onest(12.5)).foregroundStyle(p.note)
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
                        .foregroundStyle(selected ? .white : p.text)
                        .background(selected ? blue : Color.clear,in:Capsule())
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
                    .offset(y:prefs.positionTop ? -24 : 24)
            }
            .clipShape(RoundedRectangle(cornerRadius:28,style:.continuous))
            .accessibilityElement(children:.ignore).accessibilityLabel("Предпросмотр капсулы")
            SettingRow(palette:p,symbol:"waveform",title:"Капсула",detail:"Отклик на голос") {
                segments("Вид",[(0,"Линза"),(2,"Угу"),(3,"Орбита"),(4,"Капли")],$prefs.look).frame(width:432)
            }
            SettingRow(palette:p,symbol:"sparkles",title:"Анимация",detail:"Упрощённая меняет только уровень сигнала") {
                segments("Анимация",[(false,"Продвинутая"),(true,"Упрощённая")],$prefs.simple).frame(width:246)
            }
            HStack(spacing:10) {
                SettingRow(palette:p,symbol:"rectangle.inset.filled",title:"Положение",detail:"На экране Mac") {
                    segments("Положение",[(true,"Сверху"),(false,"Снизу")],$prefs.positionTop).frame(width:154)
                }
                SettingRow(palette:p,symbol:"timer",title:"Таймер",detail:"Показывать время записи") {
                    Toggle("Показывать таймер",isOn:$prefs.timerVisible).labelsHidden().toggleStyle(PanelSwitch())
                }
            }
            SettingRow(palette:p,symbol:"circle.lefthalf.filled",title:"Тема капсулы",detail:"В режиме «Авто» цвет зависит от темы окна Угу.") {
                segments("Тема капсулы",[(0,"Авто"),(1,"Светлая"),(2,"Графит")],$prefs.style).frame(width:253)
            }
            HStack(spacing:18) {
                Label(prefs.liveTyping ? "Завершить ввод" : "Сохранить в Угу без вставки",systemImage:"checkmark")
                Label(prefs.liveTyping ? "Отменить остаток" : "Отменить диктовку",systemImage:"xmark")
            }.font(.onest(13)).foregroundStyle(p.note).frame(height:23)
        }
        .onChange(of:prefs.look){_,_ in prefs.saveStyle()}
        .onChange(of:prefs.simple){_,_ in prefs.saveStyle()}
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didChangeOcclusionStateNotification)) { event in
            if let window = event.object as? SettingsWindow {
                previewVisible = window.occlusionState.contains(.visible)
            }
        }
        .task(id:previewVisible) {
            guard previewVisible else {return}
            // Only the visible settings preview uses a simulated signal.
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds:90_000_000)
                if Task.isCancelled {return}
                example.phase += 0.21
                let volume=0.50+0.26*sin(example.phase*1.8)+0.21*cos(example.phase*3)
                example.bars=Array(repeating:3+volume*22,count:25)
            }
        }
        .onChange(of:prefs.positionTop){_,_ in prefs.saveStyle()}
        .onChange(of:prefs.style){_,_ in prefs.saveStyle()}
        .onChange(of:prefs.timerVisible){_,_ in prefs.saveStyle()}
    }

    private func permission(_ title:String,_ explanation:String,_ allowed:Bool,_ index:Int) -> some View {
        SettingRow(palette:p,symbol:["mic","cursorarrow","keyboard"][index],title:title,detail:explanation) {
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
                        .font(.onest(31,.bold)).tracking(-1.0)
                    Text("Угу распознаёт речь на Mac. Микрофон включается по вашему запросу.")
                }
                Spacer()
                Listener(width:108).rotationEffect(.degrees(-6))
                Text("\(3-prefs.missing)/3").font(.onest(48,.bold)).tracking(-2)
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
                    .font(.onest(13)).lineSpacing(2).foregroundStyle(p.note)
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
        let suggested = memory <= 8 ? "TinyASR" : "Parakeet v3"
        return library.current == nil ? "Для Mac с \(memory) ГБ памяти подойдёт \(suggested)." :
           "Модели работают на Mac. После загрузки Угу переключится на выбранную модель."
    }
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:10) {
                if library.failed { Image(systemName:"exclamationmark.triangle") } else { Listener(width:46) }
                Text(tip).font(.onest(13)).fixedSize(horizontal:false,vertical:true)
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
        Grid(horizontalSpacing:12,verticalSpacing:8) {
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
        return VStack(alignment:.leading,spacing:3) {
            HStack(spacing:10) {
                Text(model.name).font(.onest(20,.semibold)).tracking(-0.65)
                Spacer()
                Text(model.size).font(.onest(13)).foregroundStyle(p.note)
            }
            Text(model.detail).font(.onest(13)).foregroundStyle(p.note)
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
                if local {Text("На Mac").font(.onest(12.5)).foregroundStyle(active ? p.text : p.note)}
            }.frame(height:34)
        }.padding(.horizontal,16).padding(.vertical,7).frame(height:97)
            .background {
                if active {Spectrum(colors:p.spectrum)}
                else {p.surface}
            }.clipShape(RoundedRectangle(cornerRadius:22,style:.continuous))
    }
}
