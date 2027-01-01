import Foundation
import AVFoundation
import AppKit

@main @MainActor enum LibraryCheck {
    static func until(_ condition: ()->Bool) async throws {
        for _ in 0..<6000 {
            if condition() {return}
            try await Task.sleep(nanoseconds:50_000_000)
        }
        throw NSError(domain:"Test timeout",code:1)
    }
    static func sample(_ model: SpeechModel?) throws {
        let data=try AVAudioFile(forReading:URL(fileURLWithPath:CommandLine.arguments[1]))
        let buffer=AVAudioPCMBuffer(pcmFormat:data.processingFormat,frameCapacity:AVAudioFrameCount(data.length))!
        try data.read(into:buffer)
        let text=inferenceQueue.sync { () -> String in
            guard let s=decodeAudio(buffer.floatChannelData![0],Int32(buffer.frameLength),Int32(data.processingFormat.sampleRate)) else {return ""}
            defer {free(s)}
            return String(cString:s)
        }
        print("Проверка аудио",model?.name ?? "?",text.count,"символов")
        precondition(!text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
    }
    static func playIfRequested(_ model: SpeechModel?) async throws {
        guard CommandLine.arguments.contains("--stream") else { return }
        _ = NSApplication.shared
        let data = try AVAudioFile(forReading:URL(fileURLWithPath:CommandLine.arguments[1]))
        let rate = Int(data.processingFormat.sampleRate)
        let input = Speech()
        let field = Editor()
        let draft = LiveDraft(initial:field.range)
        let long = CommandLine.arguments.contains("--long")
        var remote: Fixture?
        if CommandLine.arguments.contains("--external") {
            guard AXIsProcessTrusted() else { print("SKIP: no Accessibility permission"); exit(77) }
            let host = URL(fileURLWithPath:CommandLine.arguments[0]).deletingLastPathComponent().appendingPathComponent("check-host")
            guard let fixture = try Fixture(host.path), fixture.canRevise, fixture.check("") else {
                print("Missing child text view"); exit(1)
            }
            remote = fixture
        }
        let session = remote.map { DraftSession(field:$0,initial:$0.range,notify:{_ in}) }
        defer {
            if let remote, remote.child.isRunning { remote.child.terminate() }
        }
        var partials = 0, finals = 0, errors = 0
        input.onDecodeError = { errors += 1 }
        input.onText = { _,text,final in
            session?.receive(text,final:final)
            let before = field.writes
            draft.receive(text, final:final, in:field)
            if final && !text.isEmpty { finals += 1 }
            if !final && before != field.writes { partials += 1 }
        }
        let chunk = AVAudioPCMBuffer(pcmFormat:data.processingFormat,frameCapacity:AVAudioFrameCount(rate/20))!
        let began = ProcessInfo.processInfo.systemUptime
        let repetitions = long ? 1 + 600 * rate / max(1,Int(data.length) + rate/2) : 1
        var processed = 0
        func send(_ frames: [Float]) async throws {
            input.feed(frames,rate)
            processed += frames.count
            let delay = began + Double(processed)/Double(rate) - ProcessInfo.processInfo.systemUptime
            if delay > 0 { try await Task.sleep(nanoseconds:UInt64(delay * 1e9)) }
        }
        for i in 0..<repetitions {
            data.framePosition = 0
            while data.framePosition < data.length {
                try data.read(into:chunk,frameCount:chunk.frameCapacity)
                if chunk.frameLength == 0 { break }
                let frames = UnsafeBufferPointer(start:chunk.floatChannelData![0],count:Int(chunk.frameLength))
                try await send(Array(frames))
            }
            if long {
                try await send(Array(repeating:0,count:rate/2))
                if (i+1).isMultiple(of:10) {
                    print("Processed",processed/rate,"s",finals,"segments",partials,"live edits")
                    fflush(stdout)
                }
            }
        }
        await withCheckedContinuation { (done:CheckedContinuation<Void,Never>) in
            input.flush { done.resume() }
        }
        precondition(draft.failure == nil && !draft.transcript.isEmpty && errors == 0)
        if long { precondition(processed >= 600 * rate && finals >= repetitions && partials > 0) }
        print("Seconds:",processed/rate,"cycles:",repetitions,"finals:",finals,"decode errors:",errors)
        field.check(draft.transcript)
        if let remote, let session {
            let status = await withCheckedContinuation { result in session.drain { result.resume(returning:$0) } }
            guard status.failure == nil, !status.unverified, draft.transcript == session.transcript,
                  remote.check(draft.transcript) else { print("External field mismatch"); exit(1) }
            print("External macOS field matched the entire transcript, markers intact")
        }
        print(model?.name ?? "?", "AppKit OK, characters:",draft.transcript.count,"live writes:",partials)
    }
    static func main() async throws {
        guard CommandLine.arguments.count > 1 else {
            print("Usage: bash Tests/check.sh path/to/mono.wav [--isolated [--tinyasr] | --download | --all] [--stream [--long] [--external]]")
            exit(2)
        }
        let catalog=SpeechModel.read(from:URL(fileURLWithPath:"Models.json"))
        precondition(Set(catalog.map(\.id)).count == 7)
        let whisperTiny = catalog.first { $0.id == "whisper-tiny-int8" }!
        let turbo = catalog.first { $0.id == "whisper-turbo-int8" }!
        let id="LiraTest"+UUID().uuidString
        let defaults=UserDefaults(suiteName:id)!
        let fm=FileManager.default
        let temp=fm.temporaryDirectory.appendingPathComponent(id)
        try fm.createDirectory(at:temp,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:temp); defaults.removePersistentDomain(forName:id)}
        let store=ModelStore(root:temp,shared:ModelStore.local.shared)
        let empty=ModelLibrary(catalog:catalog,store:ModelStore(root:temp,shared:temp),defaults:defaults)
        empty.start()
        precondition(!empty.ready && empty.pending == nil)
        if CommandLine.arguments.contains("--isolated") {
            // A new installation, with no shared models or microphone.
            let tiny = CommandLine.arguments.contains("--tinyasr") ? catalog.first { $0.id == "tinyasr-en-ru-uk" }! : whisperTiny
            empty.choose(tiny)
            try await until{empty.pending == nil}
            guard empty.ready && empty.current?.id == tiny.id else {
                print(empty.message)
                exit(3)
            }
            try sample(empty.current)
            try await playIfRequested(empty.current)
            let next=ModelLibrary(catalog:catalog,store:ModelStore(root:temp,shared:temp),defaults:defaults)
            next.start()
            try await until{next.pending == nil}
            precondition(next.ready && next.current?.id == tiny.id)
            print("First launch, download, recognition and offline reload OK")
            return
        }
        let library=ModelLibrary(catalog:catalog,store:store,defaults:defaults)
        library.start()
        try await until{library.pending == nil}
        precondition(library.ready && library.current?.id == catalog[0].id)
        try sample(library.current)
        try await playIfRequested(library.current)
        // A long run exercises one model only. Never implicitly start a second soak test.
        if CommandLine.arguments.contains("--long") { return }
        let tiny=whisperTiny
        let testFile=temp.appendingPathComponent("bad.txt")
        try Data([0,2,4,8]).write(to:testFile)
        let bad=SpeechModel.Part(name:"bad.txt",bytes:4,digest:String(repeating:"0",count:64))
        do {try bad.verify(testFile); fatalError("Хеш не проверен")} catch ModelFailure.invalid {}
        let none=SpeechModel(id:"absent",repo:"",rev:"",files:[bad])
        let broken=temp.appendingPathComponent(none.id)
        try fm.createDirectory(at:broken,withIntermediateDirectories:false)
        try fm.moveItem(at:testFile,to:broken.appendingPathComponent(bad.name))
        let failure=ModelLibrary(catalog:catalog+[none],store:store,defaults:defaults)
        failure.start()
        try await until{failure.pending == nil}
        failure.choose(none)
        try await until{failure.pending == nil}
        precondition(failure.failed && failure.ready && failure.current?.id == catalog.first?.id)
        print("Нет файлов, проверка SHA-256, сохранение рабочей модели при ошибке OK")
        library.choose(turbo)
        try await until{library.pending == nil}
        precondition(library.current?.id == turbo.id)
        try sample(library.current)
        try await playIfRequested(library.current)
        if CommandLine.arguments.contains("--download") {
            library.choose(tiny)
            try await until{(library.percent ?? 0)>0 || library.pending == nil}
            library.cancel()
            try await until{library.pending == nil}
            precondition(!library.failed && library.current?.id == turbo.id && store.candidates(tiny).isEmpty)
            precondition(tryNoPartial(fm,temp))
            print("Отмена в процессе загрузки, очистка и сохранение активной модели OK")
            library.canSwap={false}
            library.choose(tiny)
            try await until{library.percent == nil}
            guard library.pending?.id == tiny.id else {
                print("Ошибка загрузки",library.message);exit(5)
            }
            precondition(library.ready && library.current?.id == turbo.id)
            library.canSwap={true}
            library.resume()
            try await until{library.pending == nil}
            precondition(library.current?.id == tiny.id)
            try sample(library.current)
            let reload=ModelLibrary(catalog:catalog,store:store,defaults:defaults)
            reload.start()
            try await until{reload.pending == nil}
            precondition(reload.current?.id == tiny.id)
            try fm.removeItem(at:temp.appendingPathComponent(tiny.id))
            print("Скачивание, отложенная активация и восстановление выбора OK")
        }
        if CommandLine.arguments.contains("--all") {
            for model in catalog where ![catalog[0].id, turbo.id, tiny.id].contains(model.id) {
                library.choose(model)
                try await until{library.pending == nil}
                guard library.current?.id == model.id else {
                    print("Ошибка",model.name,library.message)
                    exit(6)
                }
                try sample(model)
                let file=temp.appendingPathComponent(model.id)
                if fm.fileExists(atPath:file.path) {try fm.removeItem(at:file)}
            }
        }
        defaults.set("absent",forKey:"activeSpeechModel")
        let reset=ModelLibrary(catalog:catalog,store:store,defaults:defaults)
        reset.start()
        try await until{reset.pending == nil}
        precondition(reset.current?.id == catalog[0].id)
        print("Резервная модель без сети OK")
    }
    static func tryNoPartial(_ fm:FileManager,_ folder:URL)->Bool{
        !(try! fm.contentsOfDirectory(atPath:folder.path)).contains{$0.hasPrefix(".download-")}
    }
}
