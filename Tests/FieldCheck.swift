import AppKit

@main enum FieldCheck {
    @MainActor static func main() async throws {
        guard AXIsProcessTrusted() else {
            print("SKIP: no Accessibility permission. No permission requested.")
            exit(77)
        }
        guard let field = try Fixture(CommandLine.arguments[1]) else { print("No fixture"); exit(1) }
        defer { if field.child.isRunning { field.child.terminate() } }
        guard field.canRevise, field.check("") else { print("No editable test field"); exit(1) }
        let draft = DraftSession(field:field,initial:field.range,notify:{ _ in })
        func drain() async -> DeliveryStatus {
            await withCheckedContinuation { result in draft.drain { result.resume(returning:$0) } }
        }
        let began = ProcessInfo.processInfo.systemUptime
        for _ in 0..<2 { draft.receive("Я иду на встречу",final:false) }
        let preview = await drain()
        guard ProcessInfo.processInfo.systemUptime - began > 0.20, preview.failure == nil, field.check("Я иду на встречу") else { print("Preview failed"); exit(1) }
        draft.receive("Я иду навстречу к вам.",final:true)
        for i in 1...25 {
            draft.receive("Фраза \(i)",final:false)
            draft.receive("Фраза \(i) 🧊",final:true)
        }
        let status = await drain()
        guard status.failure == nil, !status.unverified, field.check(draft.transcript) else {
            print("Correction or ordered drain failed"); exit(1)
        }
        guard ProcessInfo.processInfo.systemUptime - began >= 1.8 else {
            print("Slow AX replacement was not exercised"); exit(1)
        }
        let final = draft.transcript
        _ = field.select(NSRange(location:0,length:0))
        draft.receive("Ручная правка.",final:true)
        let moved = await drain()
        guard moved.failure != nil, field.check(final), draft.transcript.hasSuffix("Ручная правка.") else {
            print("Moved caret failed"); exit(1)
        }
        print("Two processes, AX: timeout, partial correction, ordered 26 finals, protected cursor, intact markers OK")
    }
}
