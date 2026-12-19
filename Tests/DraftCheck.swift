import AppKit

@main enum DraftCheck {
    static func main() {
        _ = NSApplication.shared
        let examples = [
            ("Я иду на встречу", "Я иду навстречу к вам."),
            ("Я буду дома", "Я буду"),
            ("Привет Антон", "Привет, Антон!"),
            ("если будет время", "Если будет время."),
            ("Один два", "Два"),
            ("Пять", "Пять минут"),
            ("Первая фраза", "Первая фраза"),
            ("Кофе ☕️", "Чай 🫖"),
            ("cafe\u{301}", "café!"),
            ("Шум", "")
        ]
        for (i,pair) in examples.enumerated() {
            let field = Editor()
            field.keepSelected = i.isMultiple(of:2)
            let draft = LiveDraft(initial: field.range,wait:{_ in})
            draft.receive(pair.0, final:false, in:field)
            field.check("")
            draft.receive(pair.0+" ещё", final:false, in:field)
            field.check(pair.0)
            draft.receive(pair.1, final:true, in:field)
            field.check(pair.1)
            draft.receive("До", final:false, in:field)
            draft.receive("До завтра", final:false, in:field)
            draft.receive("До завтра.", final:true, in:field)
            let expected = pair.1.isEmpty ? "До завтра." : pair.1+" До завтра."
            field.check(expected)
            precondition(draft.failure == nil && draft.transcript == expected && field.committed.isEmpty)
        }
        for kind in 0..<8 {
            let field = Editor()
            let draft = LiveDraft(initial: field.range,wait:{_ in})
            for _ in 0..<2 { draft.receive("На встречу", final:false, in:field) }
            switch kind {
            case 0: field.view.setSelectedRange(field.initial)
            case 1: field.view.string = field.before+"На встрече"+field.after
                    field.view.setSelectedRange(NSRange(location: field.initial.location+10, length:0))
            case 2: field.error = "Смена окна"
            case 3: field.reject = true
            case 4: field.drop = true
            case 5: field.moveAfterSelect = true
            case 6: field.readable = false
            default: field.hideCaret = true
            }
            let saved = field.view.string
            draft.receive("Навстречу.", final:true, in:field)
            draft.receive("Финал.", final:true, in:field)
            precondition(draft.failure != nil && draft.transcript == "Навстречу. Финал.")
            precondition(field.view.string == saved && field.committed.isEmpty)
        }
        for hidden in [true,false] {
            let field = Editor()
            field.canRevise = false
            field.hideCaret = hidden
            let draft = LiveDraft(initial:field.range,wait:{_ in})
            for _ in 0..<2 { draft.receive("На встречу", final:false, in:field) }
            field.check("")
            draft.receive("Навстречу!", final:true, in:field)
            draft.receive("Дальше.", final:true, in:field)
            field.check("Навстречу! Дальше.")
            precondition(field.committed == ["Навстречу!", " Дальше."])
        }
        let field = Editor()
        let draft = LiveDraft(initial:field.range,wait:{_ in})
        field.view.setSelectedRange(NSRange(location:0,length:2))
        draft.receive("Нет", final:true, in:field)
        precondition(draft.failure != nil && field.writes == 0)
        print("AppKit OK: 10 revisions, 8 interruptions, 2 final-only modes, initial selection protected")
    }
}
