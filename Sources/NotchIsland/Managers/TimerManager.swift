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
