import AppKit

@main enum RoutingCheck {
    static func main() {
        _ = NSApplication.shared
        for scenario in ["paste","keyboard","changed","disabled","focus","late","partial","ignored","later"] {
            let e = Editor()
            var ticks = 0
            let draft = LiveDraft(initial:e.range,wait:{_ in
                ticks += 1
                if ticks == 9 {
                    if scenario == "focus" { e.error = "смена поля" }
                    if scenario == "changed" {
                        e.view.string = e.before + "X" + e.after.dropFirst()
                        e.view.setSelectedRange(e.initial)
                    }
                    if scenario == "late" {
                        e.drop = false
                        _ = e.write("Тест.")
                    }
                }
            })
            if scenario == "later" { draft.receive("До.",final:true,in:e) }
            e.drop = true
            e.allowPaste = scenario != "disabled"
            e.onKeyboard = {
                if scenario == "keyboard" { e.drop = false }
                if scenario == "partial" { e.drop = false; e.takeOnce = 2; e.onKeyboard = nil }
            }
            e.ignorePaste = scenario == "ignored"
            draft.receive("Тест.",final:true,in:e)
            if ["changed","focus","disabled","ignored"].contains(scenario) {
                precondition(draft.failure != nil && e.pastes == (scenario == "ignored" ? 1 : 0),scenario)
            } else {
                precondition(draft.failure == nil,scenario)
                e.check(scenario == "later" ? "До. Тест." : "Тест.")
                if ["keyboard","late","partial"].contains(scenario) { precondition(e.pastes == 0) }
                else {
                    precondition(e.pastes == 1 && e.committed.count == 1)
                    if scenario == "paste" {
                        draft.receive("Дальше.",final:true,in:e)
                        e.check("Тест. Дальше.")
                        precondition(e.pastes == 2 && e.committed.count == 1)
                    }
                }
            }
            precondition(e.pastes == e.restored)
            e.onKeyboard = nil
        }
        for mode in ["keyboard", "suffix", "paste", "revision", "lostRead", "moved"] {
            let e = Editor()
            e.prefersKeyboard = mode != "suffix"
            e.allowPaste = true
            e.temporarilyUnavailable = true
            e.error = "Окно недоступно"
            let draft = LiveDraft(initial:e.range,wait:{_ in
                if e.temporarilyUnavailable { e.temporarilyUnavailable = false; e.error = nil }
            })
            for _ in 0..<2 { draft.receive("Тест",final:false,in:e) }
            e.check("Тест")
            precondition(e.committed == (mode == "suffix" ? [] : ["Тест"]))
            if mode == "suffix" { e.drop = true; e.onKeyboard = { e.drop = false } }
            if mode == "paste" { e.drop = true }
            if mode == "lostRead" { e.readable = false }
            if mode == "moved" { e.view.setSelectedRange(e.initial) }
            let target = mode == "revision" ? "Текст дальше" : "Тест дальше"
            draft.receive(target,final:true,in:e)
            e.onKeyboard = nil
            if ["lostRead","moved"].contains(mode) {
                precondition(draft.failure != nil && e.writes == 1 && e.pastes == 0)
            } else {
                precondition(draft.failure == nil,mode)
                e.check(target)
                if mode != "revision" { precondition(e.committed.last == " дальше") }
                precondition(e.pastes == (mode == "paste" ? 1 : 0) && e.restored == e.pastes)
            }
        }
        print("Routing checks passed")
    }
}
