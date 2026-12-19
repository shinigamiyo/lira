import AppKit

// Emulate a slow editor and a shortened replacement via the actual AX transport.
final class SlowView: NSTextView {
    override func setAccessibilitySelectedText(_ selectedText: String?) {
        if selectedText == "Я иду на встречу" { Thread.sleep(forTimeInterval:0.23) }
        if selectedText == "Я иду навстречу к вам." {
            super.setAccessibilitySelectedText("Я иду навстречу")
        } else {
            super.setAccessibilitySelectedText(selectedText)
        }
    }
}

// An invisible local text view in a separate process. No activation or keyboard input.
@main enum FieldHost {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let window = NSWindow(contentRect:NSMakeRect(0,0,500,200),styleMask:[.titled],backing:.buffered,defer:false)
        window.alphaValue = 0
        window.isExcludedFromWindowsMenu = true
        window.title = "Lira fixture"
        let view = SlowView(frame:NSMakeRect(0,0,400,150))
        view.isRichText = false
        view.string = "Лёд ❄️ [] 🧊"
        view.setSelectedRange(NSRange(location:"Лёд ❄️ [".utf16.count,length:0))
        window.contentView = view
        window.makeFirstResponder(view)
        window.orderBack(nil)
        let host = getppid()
        Timer.scheduledTimer(withTimeInterval:0.3,repeats:true) { _ in
            if getppid() != host { exit(0) }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+750) { exit(0) }
        app.run()
    }
}
