import Foundation
import Combine
import CryptoKit

// One queue owns the native recognizer. Cancelled audio jobs drain before a swap.
let inferenceQueue = DispatchQueue(label:"Lira.speech", qos:.userInitiated)

struct SpeechModel: Decodable, Identifiable {
    struct Part: Decodable {
        let name: String
        let bytes: Int64
        let digest: String
        func matchesSize(_ url: URL) -> Bool {
            guard let attrs = try? FileManager.default.attributesOfItem(atPath:url.path),
                  attrs[.type] as? FileAttributeType == .typeRegular else {return false}
            return (attrs[.size] as? NSNumber)?.int64Value == bytes
        }
        func verify(_ url: URL) throws {
            guard matchesSize(url) else {throw ModelFailure.invalid}
            let input = try FileHandle(forReadingFrom:url)
            defer {try? input.close()}
            var hash = SHA256()
            while let block = try input.read(upToCount:1_048_576), !block.isEmpty {
                try Task.checkCancellation()
                hash.update(data:block)
            }
            guard hash.finalize().map({String(format:"%02x",$0)}).joined() == digest else {throw ModelFailure.invalid}
        }
    }
    let id, repo, rev: String
    let files: [Part]
    var kind: Int32 {id == "tinyasr-en-ru-uk" ? 3 : id.hasPrefix("parakeet-") ? 0 : (id == "whisper-turbo-int8" ? 2 : 1)}
    var name: String {kind == 3 ? "TinyASR" : kind == 0 ? "Parakeet v3" : "Whisper " + id.split(separator:"-")[1].capitalized}
    var detail: String {
        switch id {
        case "tinyasr-en-ru-uk": return "Telegram · Диктовка на русском"
        case "whisper-tiny-int8": return "Короткие фразы на русском"
        case "whisper-base-int8": return "Для коротких заметок"
        case "whisper-small-int8": return "Повседневная диктовка"
        case "whisper-medium-int8": return "Для более мощных Mac"
        case "whisper-turbo-int8": return "Большая модель для русского"
        default: return "Несколько языков"
        }
    }
    var bytes: Int64 {files.reduce(0){$0 + $1.bytes}}
    var size: String {
        bytes < 1_000_000_000 ? "\(Int((Double(bytes)/1e6).rounded())) МБ" :
            String(format:"%.2f ГБ", Double(bytes)/1e9).replacingOccurrences(of:".",with:",")
    }
    static func read(from url:URL?) -> [SpeechModel] {
        guard let url, let data = try? Data(contentsOf:url),
              let entries = try? JSONDecoder().decode([SpeechModel].self,from:data) else {return []}
        return entries
    }
    func activate(at folder:URL) -> Bool {
        let paths = files.map { folder.appendingPathComponent($0.name).path }
        if kind == 3 {return paths.count == 2 && prepare(paths[0],paths[1],nil,nil,kind) == 1}
        guard paths.count == (kind == 0 ? 4 : 3) else {return false}
        return prepare(paths[0], paths[1], kind == 0 ? paths[2] : nil, paths.last!, kind) == 1
    }
}

enum ModelFailure: LocalizedError {
    case space, invalid, server, engine
    var errorDescription: String? {
        switch self {
        case .invalid: return "Файлы не прошли проверку. Скачайте модель заново."
        case .space: return "Мало места на диске. Освободите место и повторите."
        case .server: return "Сервер не отдал файл. Повторите загрузку позже."
        case .engine: return "Не удалось запустить модель. Попробуйте другую."
        }
    }
}

private final class PartProgress: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    let count: Int64
    let update: @Sendable (Int64)->Void
    init(_ count:Int64, _ update:@escaping @Sendable (Int64)->Void) {
        self.count=count
        self.update=update
    }
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten:Int64, totalBytesWritten:Int64, totalBytesExpectedToWrite:Int64) {
        if totalBytesWritten > count {downloadTask.cancel(); return}
        update(totalBytesWritten)
    }
    func urlSession(_ session: URLSession, downloadTask:URLSessionDownloadTask, didFinishDownloadingTo location:URL) {}
}

struct ModelStore {
    let root: URL
    let shared: URL
    static var local: ModelStore {
        let base=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
        return ModelStore(root:base.appendingPathComponent("Lira/Models"),shared:base.appendingPathComponent("OpenBot/runtimes"))
    }
    func candidates(_ model:SpeechModel) -> [URL] {
        [root,shared].map{$0.appendingPathComponent(model.id)}.filter { dir in
            model.files.allSatisfy{$0.matchesSize(dir.appendingPathComponent($0.name))}
        }
    }
    // Called off the main thread. The shared directory is strictly read-only.
    func verified(_ model:SpeechModel) async throws -> URL {
        for dir in candidates(model) {
            do {
                for part in model.files {try part.verify(dir.appendingPathComponent(part.name))}
                return dir
            } catch {try Task.checkCancellation()}
        }
        throw ModelFailure.invalid
    }
    func install(_ model:SpeechModel, progress:@escaping @Sendable (Double)->Void) async throws -> URL {
        let fm=FileManager.default
        try Task.checkCancellation()
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        if let room = try root.resourceValues(forKeys:[.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage,
           room < model.bytes + 150_000_000 {throw ModelFailure.space}
        let stage=root.appendingPathComponent(".download-" + UUID().uuidString)
        try fm.createDirectory(at:stage,withIntermediateDirectories:false)
        defer {try? fm.removeItem(at:stage)}
        let config=URLSessionConfiguration.ephemeral
        config.urlCredentialStorage=nil
        config.httpCookieStorage=nil
        config.timeoutIntervalForRequest=60
        config.timeoutIntervalForResource=3600
        let session=URLSession(configuration:config)
        defer {session.invalidateAndCancel()}
        var done:Int64=0
        for part in model.files {
            try Task.checkCancellation()
            let prior=done
            let meter=PartProgress(part.bytes) { written in
                progress(Double(prior+written)/Double(model.bytes))
            }
            let remote = model.kind == 3 ? "models/" + part.name : part.name
            guard let url=URL(string:"https://huggingface.co/\(model.repo)/resolve/\(model.rev)/\(remote)") else {throw ModelFailure.server}
            let (tmp,response)=try await session.download(from:url,delegate:meter)
            defer {try? fm.removeItem(at:tmp)}
            guard let http=response as? HTTPURLResponse, http.statusCode == 200,
                  http.url?.scheme == "https" else {throw ModelFailure.server}
            try Task.checkCancellation()
            try part.verify(tmp)
            try fm.moveItem(at:tmp,to:stage.appendingPathComponent(part.name))
            done += part.bytes
            progress(Double(done)/Double(model.bytes))
        }
        try Task.checkCancellation()
        let destination=root.appendingPathComponent(model.id)
        if fm.fileExists(atPath:destination.path) {
            _ = try fm.replaceItemAt(destination,withItemAt:stage)
        } else {try fm.moveItem(at:stage,to:destination)}
        return destination
    }
}

// UI transitions run on main. File I/O is asynchronous and never runs on the audio queue.
@MainActor final class ModelLibrary: ObservableObject {
    let catalog: [SpeechModel]
    let store: ModelStore
    let defaults: UserDefaults
    @Published private(set) var installed=Set<String>()
    @Published private(set) var current: SpeechModel?
    @Published private(set) var pending: SpeechModel?
    @Published private(set) var percent: Int?
    @Published private(set) var message=""
    @Published private(set) var failed=false
    @Published private(set) var switching=false
    var canSwap: () -> Bool = {true}
    var stateChanged: () -> Void = {}
    var ready: Bool {current != nil && !switching}
    private var transfer: Task<Void,Never>?
    private var prepared: URL?
    private var blocked=Set<String>()
    private var alternatives: [SpeechModel]=[]
    private var starting=false
    private var attempt=UUID()
    private let key="activeSpeechModel"

    init(catalog:[SpeechModel]=SpeechModel.read(from:Bundle.main.url(forResource:"Models",withExtension:"json")),
         store:ModelStore = .local, defaults:UserDefaults = .standard) {
        self.catalog=catalog
        self.store=store
        self.defaults=defaults
        refresh()
    }
    func refresh() {
        let available=Set(catalog.filter{!store.candidates($0).isEmpty}.map(\.id)).subtracting(blocked)
        if installed != available {installed=available}
    }
    func preview() {
        installed=Set(catalog.prefix(2).map(\.id))
        current=catalog.first
    }
    func start() {
        guard pending == nil, current == nil else {return}
        refresh()
        let saved=defaults.string(forKey:key)
        alternatives=catalog.filter{installed.contains($0.id)}
        if let i=alternatives.firstIndex(where:{$0.id == saved}) {
            let item=alternatives.remove(at:i)
            alternatives.insert(item,at:0)
        }
        starting=true
        startNext()
    }
    private func startNext() {
        if alternatives.isEmpty {
            starting=false
            failed=true
            if message.isEmpty {message=catalog.isEmpty ? "Не удалось прочитать каталог моделей." : "Скачайте модель, чтобы начать диктовку."}
            stateChanged()
            return
        }
        let model=alternatives.removeFirst()
        select(model,download:false)
    }
    func choose(_ model:SpeechModel) {
        guard pending == nil, model.id != current?.id else {return}
        let allowDownload = !installed.contains(model.id)
        refresh()
        select(model,download:allowDownload && !installed.contains(model.id))
    }
    private func select(_ model:SpeechModel, download:Bool) {
        pending=model
        percent=download ? 0 : nil
        message=download ? "Загрузка с Hugging Face" : "Проверяю файлы…"
        failed=false
        let token=UUID()
        attempt=token
        stateChanged()
        transfer=Task { @MainActor [weak self,store] in
            do {
                let folder:URL
                if download {
                    folder=try await store.install(model){[weak self] value in
                        DispatchQueue.main.async { [weak self] in
                            let next=min(100, Int(value*100))
                            if let self, self.attempt == token, let p=self.percent, p < next {self.percent=next}
                        }
                    }
                } else {folder=try await store.verified(model)}
                guard let self, self.attempt == token else {return}
                self.transfer=nil
                self.percent=nil
                self.blocked.remove(model.id)
                self.installed.insert(model.id)
                self.prepared=folder
                self.resume()
            } catch {
                guard let self, self.attempt == token else {return}
                if Task.isCancelled {self.finish(nil,"Загрузка отменена",cancelled:true); return}
                if !download {self.blocked.insert(model.id)}
                let info:String
                if let failure=error as? ModelFailure {info=failure.localizedDescription}
                else if (error as NSError).code == NSFileWriteOutOfSpaceError {info=ModelFailure.space.localizedDescription}
                else if error is URLError {info="Проверьте интернет и повторите загрузку."}
                else {info="Проверьте доступ к файлам и свободное место."}
                self.finish(nil,info)
            }
        }
    }
    func cancel() {
        guard percent != nil else {return}
        message="Отменяю загрузку…"
        transfer?.cancel()
    }
    func resume() {
        guard let model=pending,let folder=prepared,!switching else {return}
        guard canSwap() else {message="Включу после диктовки";return}
        switching=true
        message="Включаю модель…"
        stateChanged()
        inferenceQueue.async {
            let ok=model.activate(at:folder)
            DispatchQueue.main.async { [weak self] in
                self?.finish(ok ? model : nil,ok ? "" : ModelFailure.engine.localizedDescription)
            }
        }
    }
    private func finish(_ model:SpeechModel?,_ note:String,cancelled:Bool=false) {
        transfer=nil
        percent=nil
        prepared=nil
        pending=nil
        switching=false
        message=note
        failed=model == nil && !cancelled
        refresh()
        if let model {
            let saved=defaults.string(forKey:key)
            if starting,let saved,saved != model.id {message="Прошлая модель недоступна. Включена \(model.name)."}
            current=model
            defaults.set(model.id,forKey:key)
            starting=false
            alternatives=[]
        }
        if starting {startNext();return}
        stateChanged()
    }
}
