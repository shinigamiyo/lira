import Foundation

// Hold the main queue back until all test frames have been submitted.
// This intentionally does not use a microphone or activate an application.
@main enum SessionCheck {
    static func main() async {
        var monitor = InputHealth(start:0)
        for t in 0...650 {
            precondition(monitor.check(now:Double(t),running:true,lastFrame:Double(t)) == .ok)
        }
        precondition(monitor.check(now:653,running:true,lastFrame:650) == .waiting)
        precondition(monitor.check(now:654,running:false,lastFrame:nil) == .restart)
        precondition(monitor.check(now:654.2,running:true,lastFrame:654.2) == .ok)
        precondition(monitor.check(now:662,running:true,lastFrame:662) == .ok)
        precondition(monitor.attempts == 0 && monitor.interrupted)
        var lost = InputHealth(start:0)
        var retries = 0, ended = false
        for t in 1...30 {
            let action = lost.check(now:Double(t),running:false,lastFrame:nil)
            if action == .restart { retries += 1 }
            if action == .end { ended = true; break }
        }
        precondition(ended && retries == 3)
        let stream = Speech(decode:{ data,hz in "\(hz)/\(data.count)" })
        var received = [String]()
        stream.onText = { _,text,final in if final {received.append(text)} }
        let first = AudioPort(stream)
        first.push([Float](repeating:0.25,count:8000),rate:16000)
        first.close()
        first.push([Float](repeating:0.25,count:999),rate:16000)
        let second = AudioPort(stream)
        second.push([Float](repeating:0.4,count:24000),rate:48000)
        second.push([Float](repeating:0.2,count:3000),rate:16000)
        second.close()
        await withCheckedContinuation { (done:CheckedContinuation<Void,Never>) in
            stream.flush { done.resume() }
        }
        precondition(received == ["16000/10000","48000/30000","16000/5000"], "\(received)")
        let cancelled = Speech(decode:{ _,_ in "Лишний текст" })
        let gate = DispatchSemaphore(value:0)
        inferenceQueue.async { gate.wait() }
        var deliveries = 0
        cancelled.onText = { _,_,_ in deliveries += 1 }
        cancelled.feed([Float](repeating:0.2,count:16000),16000)
        cancelled.flush()
        cancelled.cancel()
        gate.signal()
        await withCheckedContinuation { (done:CheckedContinuation<Void,Never>) in
            cancelled.flush { done.resume() }
        }
        precondition(deliveries == 0)
        let failed = Speech(decode:{ _,_ in nil })
        var issues = 0
        failed.onDecodeError = { issues += 1 }
        failed.feed([Float](repeating:0.2,count:4000),16000)
        await withCheckedContinuation { (done:CheckedContinuation<Void,Never>) in
            failed.flush { done.resume() }
        }
        precondition(issues == 1)
        print("Cancelled work suppressed, decode failure surfaced OK")
        print("650 s, silent device, restart, retry exhaustion, stale port, format switch, final drain OK")
    }
}
