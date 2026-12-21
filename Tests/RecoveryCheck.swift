import AppKit

// These are isolated NSTextViews. No workspace, pasteboard or key events.
@main enum RecoveryCheck {
    static func main() {
        _ = NSApplication.shared
        var failed = [String]()
        for scenario in ["normal", "late", "reported", "partial", "partialEmoji", "moved", "ignored", "overwritten", "before"] {
            let field = Editor()
            let draft = LiveDraft(initial:field.range,wait:{_ in})
            let first = "Первая фраза.", second = "Путь 🧊 через льды.", third = "Дальше."
            draft.receive(first, final:true, in:field)
            switch scenario {
            case "late": field.hiddenReadsAfterWrite = 3
            case "reported": field.acceptButReportFailure = true
            case "partial": field.takeOnce = 4
            case "partialEmoji": field.takeOnce = 7
            case "moved": field.view.setSelectedRange(field.initial)
            case "ignored": field.drop = true
            case "overwritten":
                field.view.string = field.before+"Важное письмо."+field.after
                field.view.setSelectedRange(NSRange(location:field.initial.location + first.utf16.count,length:0))
            case "before": field.staleReads = 2
            default: break
            }
            let prior = field.view.string
            draft.receive(second, final:true, in:field)
            field.drop = false
            field.hiddenReadsAfterWrite = 0
            draft.receive(third, final:true, in:field)
            let transcript = [first,second,third].joined(separator:" ")
            let ok: Bool
            if ["moved","ignored","overwritten"].contains(scenario) {
                ok = draft.failure != nil && field.view.string == prior
            } else {
                ok = draft.failure == nil && field.view.string == field.before + transcript + field.after
                    && field.writes == (scenario.hasPrefix("partial") ? 4 : 3)
            }
            let suffix = draft.status.remainder(in:draft.transcript)
            if scenario == "ignored" {
                if suffix != " " + second + " " + third { failed.append("missing suffix") }
            } else if suffix != nil { failed.append("unproven suffix") }
            if !ok || draft.transcript != transcript { failed.append(scenario) }
        }
        do {
            let field = Editor()
            let draft = LiveDraft(initial:field.range,wait:{ _ in })
            for _ in 0..<2 { draft.receive("На встречу",final:false,in:field) }
            field.takeOnce = 3
            draft.receive("Навстречу к вам.",final:true,in:field)
            if field.view.string != field.before+"Навстречу к вам."+field.after || draft.failure != nil {
                failed.append("partial correction")
            }
        }
        do {
            let field = Editor()
            var waiting = 0
            let draft = LiveDraft(initial:field.range,wait:{ _ in
                waiting += 1
                if waiting == 7 { field.view.setAccessibilitySelectedText("Готово") }
            })
            field.drop = true
            draft.receive("Готово",final:true,in:field)
            if field.writes != 1 || draft.failure != nil { failed.append("delayed paste") }
        }
        do {
            let field = Editor()
            let draft = LiveDraft(initial:field.range,wait:{ _ in })
            field.canRevise = false
            field.takeOnce = 3
            draft.receive("Точка.",final:true,in:field)
            if field.committed != ["Точка.","ка."] || draft.failure != nil { failed.append("keyboard suffix") }
        }
        do {
            let field = Editor()
            let draft = LiveDraft(initial:field.range,wait:{ _ in })
            field.reject = true
            field.writeUnsupported = true
            draft.receive("Привет",final:false,in:field)
            draft.receive("Привет",final:false,in:field)
            field.reject = false
            draft.receive("Привет!",final:true,in:field)
            if draft.failure != nil || field.committed != ["Привет!"] { failed.append("unsupported fallback") }
        }
        do {
            let field = Editor()
            let draft = LiveDraft(initial:field.range,wait:{ _ in })
            draft.receive("До.",final:true,in:field)
            field.onWrite = { field.error = "Смена окна"; field.onWrite = nil }
            field.takeOnce = 4
            draft.receive("Новый абзац.",final:true,in:field)
            if draft.failure == nil || draft.status.remainder(in:draft.transcript) != nil || field.writes != 2 {
                failed.append("focus change after partial")
            }
        }
        for mode in ["final","partial","late","changed"] {
            let field = Editor()
            let draft = LiveDraft(initial:field.range,wait:{_ in})
            field.drop = true
            field.onKeyboard = { field.drop = false; field.onKeyboard = nil }
            if mode != "final" {
                for _ in 0..<2 { draft.receive("Тест",final:false,in:field) }
                if mode == "late" {
                    field.view.string += "!"
                    field.view.setSelectedRange(field.initial)
                }
                if mode == "changed" { field.error = "Смена поля" }
            }
            draft.receive("Тест.",final:true,in:field)
            if mode == "late" || mode == "changed" {
                if !field.committed.isEmpty || draft.failure == nil { failed.append(mode) }
            } else if field.committed != ["Тест."] || draft.failure != nil ||
                      field.view.string != field.before+"Тест."+field.after { failed.append(mode) }
            field.onKeyboard = nil
        }
        do {
            let field = Editor()
            field.view.string = "\n"
            field.view.setSelectedRange(NSRange(location:0,length:0))
            field.onWrite = {
                field.view.string = "Тест"
                field.view.setSelectedRange(NSRange(location:4,length:0))
                field.onWrite = nil
            }
            let draft = LiveDraft(initial:field.range,wait:{_ in})
            draft.receive("Тест",final:true,in:field)
            draft.receive("ещё",final:true,in:field)
            if draft.failure != nil || field.view.string != "Тест ещё" { failed.append("empty line") }
        }
        if !failed.isEmpty { print("FAIL:",failed); exit(1) }
        print("Late, ambiguous, partial, ignored, manual edit and control cases passed")
    }
}
