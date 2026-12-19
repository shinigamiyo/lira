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
        var partials = 0
        input.onText = { _,text,final in
            let before = field.writes
            draft.receive(text, final:final, in:field)
            if !final && before != field.writes { partials += 1 }
        }
        let chunk = AVAudioPCMBuffer(pcmFormat:data.processingFormat,frameCapacity:AVAudioFrameCount(rate/20))!
        while data.framePosition < data.length {
            try data.read(into:chunk,frameCount:chunk.frameCapacity)
            if chunk.frameLength == 0 { break }
            let frames = UnsafeBufferPointer(start:chunk.floatChannelData![0],count:Int(chunk.frameLength))
            input.feed(Array(frames),rate)
            try await Task.sleep(nanoseconds:50_000_000)
        }
        await withCheckedContinuation { (done:CheckedContinuation<Void,Never>) in
            input.flush { done.resume() }
        }
        precondition(draft.failure == nil && !draft.transcript.isEmpty)
        field.check(draft.transcript)
        print(model?.name ?? "?", "AppKit OK, characters:",draft.transcript.count,"live writes:",partials)
    }
    static func main() async throws {
        guard CommandLine.arguments.count > 1 else {
            print("Usage: bash Tests/check.sh path/to/mono.wav [--isolated | --download | --all] [--stream]")
            exit(2)
        }
        let catalog=SpeechModel.read(from:URL(fileURLWithPath:"Models.json"))
        precondition(Set(catalog.map(\.id)).count == 6)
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
            let tiny=catalog[2]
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
        let tiny=catalog[2]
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
        library.choose(catalog[1])
        try await until{library.pending == nil}
        precondition(library.current?.id == catalog[1].id)
        try sample(library.current)
        try await playIfRequested(library.current)
        if CommandLine.arguments.contains("--download") {
            library.choose(tiny)
            try await until{(library.percent ?? 0)>0 || library.pending == nil}
            library.cancel()
            try await until{library.pending == nil}
            precondition(!library.failed && library.current?.id == catalog[1].id && store.candidates(tiny).isEmpty)
            precondition(tryNoPartial(fm,temp))
            print("Отмена в процессе загрузки, очистка и сохранение активной модели OK")
            library.canSwap={false}
            library.choose(tiny)
            try await until{library.percent == nil}
            guard library.pending?.id == tiny.id else {
                print("Ошибка загрузки",library.message);exit(5)
            }
            precondition(library.ready && library.current?.id == catalog[1].id)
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
            for model in catalog.dropFirst(3) {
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
