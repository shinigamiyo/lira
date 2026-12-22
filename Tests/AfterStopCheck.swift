import Foundation
private final class Buffer: DraftField {
    var range:NSRange? = NSRange(location:0,length:0)
    var characterCount:Int? { content.utf16.count }
    var canRevise:Bool { false }
    var canPaste = true
    var blocked = false, ignored = false
    var content = ""
    var pastes = 0, restores = 0, keys = 0
    func problem() -> String? { blocked ? "Смена окна" : nil }
    func read(_ span:NSRange) -> String? { content }
    func select(_ span:NSRange) -> Bool { fatalError() }
    func write(_ value:String) -> Bool { fatalError() }
    func sendFinal(_ value:String) -> Bool { keys += 1; content = value; return true }
    func beginPaste(_ text:String,valid:()->Bool) -> (() -> Void)? {
        precondition(valid())
        pastes += 1
        if !ignored { content = text; range = NSRange(location:text.utf16.count,length:0) }
        return { self.restores += 1 }
    }
}
@main enum AfterStopCheck {
    static func main() async {
        for mode in ["normal","cancel","focus","cursor","ignored","disabled","empty"] {
            let b = Buffer()
            let w = DraftSession(field:b,initial:b.range,afterStop:true,notify:{_ in fatalError()})
            if mode != "empty" {
                w.receive("Черновик",final:false)
                precondition(w.preview == "Черновик")
                w.receive("Первая фраза.",final:true)
                w.receive("Вторая",final:false)
                w.receive("Вторая 🧊",final:true)
            }
            precondition(b.pastes == 0 && b.keys == 0)
            if mode == "cancel" { w.cancel() }
            if mode == "cursor" { b.range = NSRange(location:1,length:0) }
            b.blocked = mode == "focus"
            b.ignored = mode == "ignored"
            b.canPaste = mode != "disabled"
            for _ in 0..<2 {
                let result = await withCheckedContinuation { c in w.drain { c.resume(returning:$0) } }
                precondition(b.pastes == (["normal","ignored"].contains(mode) ? 1:0) && b.restores == b.pastes)
                precondition(b.keys == (mode == "disabled" ? 1:0))
                precondition(b.content == (["normal","disabled"].contains(mode) ? "Первая фраза. Вторая 🧊":""))
                precondition(result.unverified == ["disabled","ignored"].contains(mode))
                precondition((result.failure != nil) == ["cursor","focus"].contains(mode))
            }
        }
        print("7 after-stop scenarios passed")
    }
}
