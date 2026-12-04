import AppKit
import ApplicationServices

/// Yanlışlıkla ⌘Q'ya basınca uygulamanın kapanmasını engeller: çıkmak için tuşa basılı tutmak gerekir.
/// Klavye olaylarını yakalamak için Erişilebilirlik izni ister.
final class QuitGuard: ObservableObject {
    static let shared = QuitGuard()

    @Published private(set) var trusted = AXIsProcessTrusted()
    /// 0...1 arası basılı tutma ilerlemesi; basılı değilse nil.
    @Published private(set) var progress: Double?
    @Published private(set) var targetApp: NSRunningApplication?

    var holdSeconds: Double { AppSettings.shared.quitHoldSeconds }

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var retryTimer: Timer?
    private var ticker: Timer?
    private var holdStart: Date?
    private var finished = false      // süre doldu; tuş bırakılana kadar yeni basışları yut

    private static let qKey: Int64 = 12
    private static let marker: Int64 = 0x4E_49_51   // kendi gönderdiğimiz ⌘Q'yu tanımak için

    private init() {}

    func setEnabled(_ on: Bool) {
        guard on else { stop(); return }
        // İlk açılışta bir kez sistem izin penceresini göster.
        if !AXIsProcessTrusted(), !UserDefaults.standard.bool(forKey: "axPrompted") {
            UserDefaults.standard.set(true, forKey: "axPrompted")
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        }
        start()
    }

    func requestPermission() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        trusted = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        start()
    }

    private func start() {
        guard tap == nil else { return }
        trusted = AXIsProcessTrusted()
        guard trusted, installTap() else {
            // İzin verilene kadar birkaç saniyede bir yeniden dene.
            if retryTimer == nil {
                retryTimer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
                    guard let self else { return }
                    self.trusted = AXIsProcessTrusted()
                    if self.trusted, self.installTap() {
                        self.retryTimer?.invalidate(); self.retryTimer = nil
                    }
                }
            }
            return
        }
    }

    private func stop() {
        retryTimer?.invalidate(); retryTimer = nil
        cancelHold()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil; source = nil
    }

    private func installTap() -> Bool {
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, ctx in
            guard let ctx else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<QuitGuard>.fromOpaque(ctx).takeUnretainedValue()
            return me.handle(type: type, event: event)
        }
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                        options: .defaultTap, eventsOfInterest: CGEventMask(mask),
                                        callback: callback,
                                        userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        tap = t
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        return true
    }

    // Ana iş parçacığında çalışır (run loop kaynağı ana döngüde).
    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        if event.getIntegerValueField(.eventSourceUserData) == Self.marker {
            return Unmanaged.passUnretained(event)
        }

        if type == .flagsChanged {
            if !event.flags.contains(.maskCommand) { cancelHold(); finished = false }
            return Unmanaged.passUnretained(event)
        }

        guard event.getIntegerValueField(.keyboardEventKeycode) == Self.qKey else {
            return Unmanaged.passUnretained(event)
        }
        let flags = event.flags
        let isCmdQ = flags.contains(.maskCommand)
            && !flags.contains(.maskShift) && !flags.contains(.maskAlternate) && !flags.contains(.maskControl)

        if type == .keyDown {
            guard isCmdQ else { return Unmanaged.passUnretained(event) }
            if finished { return nil }
            if holdStart == nil { beginHold() }
            return nil                                    // basılı tutulana kadar ⌘Q'yu yut
        }

        // keyUp
        if holdStart != nil || finished {
            cancelHold()
            finished = false
            return nil
        }
        return Unmanaged.passUnretained(event)
    }

    private func beginHold() {
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        targetApp = app
        holdStart = Date()
        progress = 0
        ticker?.invalidate()
        let t = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func tick() {
        guard let start = holdStart else { return }
        let p = min(1, Date().timeIntervalSince(start) / max(0.5, holdSeconds))
        progress = p
        if p >= 1 {
            let app = targetApp
            finished = true
            cancelHold()
            if let app { sendQuit(to: app) }
        }
    }

    private func cancelHold() {
        ticker?.invalidate(); ticker = nil
        holdStart = nil
        if progress != nil { progress = nil }
    }

    /// Uygulamanın kendi ⌘Q davranışını (kaydedilmemiş belge uyarıları vb.) korumak için gerçek ⌘Q gönderir.
    private func sendQuit(to app: NSRunningApplication) {
        let src = CGEventSource(stateID: .privateState)
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: src, virtualKey: CGKeyCode(Self.qKey), keyDown: down) else { continue }
            e.flags = .maskCommand
            e.setIntegerValueField(.eventSourceUserData, value: Self.marker)
            e.postToPid(app.processIdentifier)
        }
    }
}
