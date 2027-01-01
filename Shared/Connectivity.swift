import Foundation
import WatchConnectivity

/// One command applied identically on both devices. `elapsed` is how far into
/// the infinite loop the workout is, so each side can seek to the same point.
struct SyncCommand {
    var kind: String            // "run", "pause" or "stop"
    var work: Int
    var rest: Int
    var elapsed: Double
    var sentAt: TimeInterval = Date().timeIntervalSince1970
    /// Orders commands across devices without trusting either clock: every sender
    /// stamps above anything it has already seen.
    var stamp: TimeInterval = 0

    var receivedAt = Date()
    var viaContext = false

    /// The loop position now. A live message is aged by this device's own stopwatch
    /// since it arrived, so the two clocks never have to agree; a saved context may
    /// have waited for ages, so the sender's timestamp is all there is to age it by.
    func currentElapsed() -> Double {
        if kind != "run" { return elapsed }
        let age = viaContext ? max(0, Date().timeIntervalSince1970 - sentAt) : Date().timeIntervalSince(receivedAt)
        return elapsed + age
    }

    var dictionary: [String: Any] {
        ["kind": kind, "work": work, "rest": rest, "elapsed": elapsed, "sentAt": sentAt, "stamp": stamp]
    }

    init(kind: String, work: Int, rest: Int, elapsed: Double) {
        self.kind = kind; self.work = work; self.rest = rest; self.elapsed = elapsed
    }

    init?(_ d: [String: Any]) {
        guard let kind = d["kind"] as? String, let work = d["work"] as? Int,
              let rest = d["rest"] as? Int, let elapsed = d["elapsed"] as? Double,
              let sentAt = d["sentAt"] as? TimeInterval else { return nil }
        self.init(kind: kind, work: work, rest: rest, elapsed: elapsed)
        self.sentAt = sentAt
        self.stamp = d["stamp"] as? TimeInterval ?? sentAt
    }
}

enum Phase {
    case prep, work, rest

    var title: String {
        switch self {
        case .prep: "GET READY"
        case .work: "WORK"
        case .rest: "REST"
        }
    }
}

/// Countdown before the first round. The loop starts at `elapsed` zero, so this
/// stretch is negative time and syncs, pauses and restores like the rest.
let prepSeconds = 5.0

/// Position in the work/rest loop for a given elapsed time.
func loopPosition(elapsed: Double, work: Int, rest: Int) -> (phase: Phase, round: Int, remaining: Double) {
    if elapsed < 0 { return (.prep, 1, min(prepSeconds, -elapsed)) }
    let cycle = Double(work + rest)
    let k = (elapsed / cycle).rounded(.down)
    let w = elapsed - k * cycle
    return w < Double(work) ? (.work, Int(k) + 1, Double(work) - w) : (.rest, Int(k) + 1, cycle - w)
}

/// The loop as it was when the app last changed it, so a relaunch can rejoin it.
enum LoopStore {
    struct Saved {
        var running: Bool
        var epoch: Double       // wall-clock start of the loop (running)
        var elapsed: Double     // position in the loop (paused)
        var work: Int
        var rest: Int
    }

    static func save(running: Bool, epoch: Double, elapsed: Double, work: Int, rest: Int) {
        let d = UserDefaults.standard
        d.set(true, forKey: "loop.active")
        d.set(running, forKey: "loop.running")
        d.set(epoch, forKey: "loop.epoch")
        d.set(elapsed, forKey: "loop.elapsed")
        d.set(work, forKey: "loop.work")
        d.set(rest, forKey: "loop.rest")
    }

    static func load() -> Saved? {
        let d = UserDefaults.standard
        guard d.bool(forKey: "loop.active") else { return nil }
        let saved = Saved(running: d.bool(forKey: "loop.running"), epoch: d.double(forKey: "loop.epoch"),
                          elapsed: d.double(forKey: "loop.elapsed"), work: d.integer(forKey: "loop.work"),
                          rest: d.integer(forKey: "loop.rest"))
        guard saved.work > 0, saved.rest > 0 else { return nil }
        if saved.running, Date().timeIntervalSince1970 - saved.epoch > 7200 { clear(); return nil }
        return saved
    }

    static func clear() { UserDefaults.standard.set(false, forKey: "loop.active") }
}

@MainActor
final class Connectivity: NSObject {
    static let shared = Connectivity()

    var onCommand: ((SyncCommand) -> Void)?
    /// Timestamp of the newest change either device has made. Kept across launches so an
    /// old saved context can never override something this device did more recently.
    private var lastHandled: TimeInterval {
        get { UserDefaults.standard.double(forKey: "sync.stamp") }
        set { UserDefaults.standard.set(newValue, forKey: "sync.stamp") }
    }

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ command: SyncCommand) {
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        var command = command
        command.stamp = max(command.sentAt, lastHandled + 0.001)
        lastHandled = command.stamp
        let message = command.dictionary.merging(themeFields) { $1 }
        if session.isReachable {
            session.sendMessage(message, replyHandler: nil, errorHandler: nil)
        }
        // Also leave it as the latest state for a counterpart that isn't running yet.
        try? session.updateApplicationContext(message)
    }

    private var themeFields: [String: Any] {
        [Theme.key: Theme.current.id, Theme.stampKey: UserDefaults.standard.double(forKey: Theme.stampKey)]
    }

    /// A theme picked on this device.
    func chooseTheme(_ id: String) {
        let d = UserDefaults.standard
        d.set(max(Date().timeIntervalSince1970, d.double(forKey: Theme.stampKey) + 0.001), forKey: Theme.stampKey)
        d.set(id, forKey: Theme.key)
        sendTheme()
    }

    /// Tells the other device the theme without disturbing the last command in the context.
    func sendTheme() {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated else { return }
        var context = session.applicationContext
        context.merge(themeFields) { $1 }
        try? session.updateApplicationContext(context)
        if session.isReachable {
            session.sendMessage(themeFields, replyHandler: nil, errorHandler: nil)
        }
    }

    /// Re-reads the other device's latest state, e.g. when coming back to the foreground.
    func reconcile() {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        receive(WCSession.default.receivedApplicationContext, viaContext: true)
        sendTheme() // in case the other device missed the last change
    }

    fileprivate func receive(_ dictionary: [String: Any], viaContext: Bool) {
        if let theme = dictionary[Theme.key] as? String {
            let d = UserDefaults.standard
            let theirs = dictionary[Theme.stampKey] as? Double ?? 0
            let ours = d.double(forKey: Theme.stampKey)
            var newer = theirs > ours
            #if os(watchOS)
            newer = newer || ours == 0 // nothing picked here yet: follow the iPhone
            #endif
            if newer {
                d.set(theirs, forKey: Theme.stampKey)
                d.set(theme, forKey: Theme.key)
            }
        }
        guard var command = SyncCommand(dictionary), command.stamp > lastHandled else { return }
        command.viaContext = viaContext
        guard command.kind != "run" || !viaContext || Date().timeIntervalSince1970 - command.sentAt < 7200 else { return }
        lastHandled = command.stamp
        onCommand?(command)
    }
}

extension Connectivity: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let context = session.receivedApplicationContext
        Task { @MainActor in
            self.receive(context, viaContext: true)
            self.sendTheme()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in self.receive(message, viaContext: false) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.receive(applicationContext, viaContext: true) }
    }

    #if os(iOS)
    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}
    nonisolated func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    #endif
}
