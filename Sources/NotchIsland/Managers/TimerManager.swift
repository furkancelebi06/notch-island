import Foundation

/// Basit geri sayım zamanlayıcısı.
final class TimerManager: ObservableObject {
    enum State { case idle, running, paused }

    @Published private(set) var state: State = .idle
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var total: TimeInterval = 0

    var onFinish: (() -> Void)?

    private var endDate = Date()
    private var ticker: Timer?

    var isRunning: Bool { state == .running }
    var isActive: Bool { state != .idle }
    var progress: Double { total > 0 ? remaining / total : 0 }

    var text: String {
        let s = Int(remaining.rounded(.up))
        if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) }
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    func start(minutes: Double) {
        total = minutes * 60
        remaining = total
        endDate = Date().addingTimeInterval(total)
        state = .running
        startTicker()
    }

    func addMinute() {
        guard isActive else { start(minutes: 1); return }
        total += 60
        remaining += 60
        if state == .running { endDate = endDate.addingTimeInterval(60) }
    }

    func toggle() {
        switch state {
        case .running:
            remaining = max(0, endDate.timeIntervalSinceNow)
            state = .paused
            ticker?.invalidate()
        case .paused:
            endDate = Date().addingTimeInterval(remaining)
            state = .running
            startTicker()
        case .idle:
            break
        }
    }

    func cancel() {
        ticker?.invalidate()
        ticker = nil
        state = .idle
        remaining = 0
        total = 0
    }

    private func startTicker() {
        ticker?.invalidate()
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func tick() {
        remaining = max(0, endDate.timeIntervalSinceNow)
        if remaining <= 0 {
            cancel()
            onFinish?()
        }
    }
}

/// Tur kaydedebilen kronometre.
final class StopwatchManager: ObservableObject {
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var isRunning = false
    @Published private(set) var laps: [TimeInterval] = []

    private var startDate: Date?
    private var accumulated: TimeInterval = 0
    private var ticker: Timer?

    var isActive: Bool { isRunning || elapsed > 0 }

    var text: String { Self.format(elapsed, centis: true) }
    var shortText: String { Self.format(elapsed, centis: false) }

    static func format(_ t: TimeInterval, centis: Bool) -> String {
        let total = Int(t)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        let cs = Int((t - Double(total)) * 100)
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return centis ? String(format: "%02d:%02d,%02d", m, s, cs) : String(format: "%02d:%02d", m, s)
    }

    func toggle() {
        if isRunning {
            accumulated += Date().timeIntervalSince(startDate ?? Date())
            startDate = nil
            isRunning = false
            ticker?.invalidate(); ticker = nil
            elapsed = accumulated
        } else {
            startDate = Date()
            isRunning = true
            let t = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in self?.tick() }
            RunLoop.main.add(t, forMode: .common)
            ticker = t
        }
    }

    func lap() {
        guard isRunning else { return }
        laps.insert(elapsed, at: 0)
    }

    func reset() {
        ticker?.invalidate(); ticker = nil
        isRunning = false
        startDate = nil
        accumulated = 0
        elapsed = 0
        laps = []
    }

    private func tick() {
        elapsed = accumulated + Date().timeIntervalSince(startDate ?? Date())
    }
}
