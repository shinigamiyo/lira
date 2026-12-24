import Foundation
private final class Chat: DraftField {
    var range:NSRange? = NSRange(location:0,length:0)
    var characterCount:Int? { content.utf16.count }
    var canRevise:Bool { false }
    var canPaste:Bool { true }
    var content = ""
    var pastes = 0, restores = 0
    func problem() -> String? { nil }
    func read(_ span:NSRange) -> String? { content }
    func select(_ span:NSRange) -> Bool { fatalError() }
    func write(_ value:String) -> Bool { fatalError() }
    func sendFinal(_ value:String) -> Bool { fatalError() }
    func beginPaste(_ text:String,valid:()->Bool) -> (() -> Void)? {
        precondition(valid())
        pastes += 1
        content += text
        range = NSRange(location:content.utf16.count,length:0)
        return { self.restores += 1 }
    }
}
@main enum ChatCheck {
    static func main() async {
        var key = DictationKey()
        precondition(key.press(1,at:0))
        precondition(!key.release(1,at:0.1))
        precondition(key.press(2,at:1))
        precondition(!key.press(2,at:1.5))
        precondition(!key.release(1,at:1.6))
        precondition(key.release(2,at:2))
        precondition(!key.release(2,at:2.1))
        for mode:FinishMode in [.insert,.save] {
            let b = Chat()
            let w = DraftSession(field:b,initial:b.range,afterStop:true,notify:{_ in fatalError()})
            w.receive("Тест",final:true)
            for _ in 0..<2 {
                let result = await withCheckedContinuation { c in w.drain(mode:mode) { c.resume(returning:$0) } }
                precondition(b.pastes == (mode == .insert ? 1:0) && b.restores == b.pastes)
                precondition(result.failure == nil && w.transcript == "Тест")
                precondition(b.content == (mode == .insert ? "Тест":""))
            }
        }
        print("Tap, hold, repeat, release, paste and save passed")
    }
}
