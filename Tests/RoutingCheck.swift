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
        print("Routing checks passed")
    }
}
