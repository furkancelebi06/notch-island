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

    private init() {}

    func setEnabled(_ on: Bool) {
        guard on else { stop(); return }
        // İzin yoksa uygulamanın her sürümünde bir kez sistem izin penceresini göster.
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        if !AXIsProcessTrusted(), UserDefaults.standard.string(forKey: "axPromptedBuild") != build {
            UserDefaults.standard.set(build, forKey: "axPromptedBuild")
            let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        }
        start()
    }

    /// İzin yoksa önce bu uygulamanın eski izin kaydını siler, sonra temiz bir izin penceresi açar.
    /// Eski sürümler başka bir imzayla kaydedildiği için listede "açık" görünen satır yeni sürüme
    /// uymuyordu; macOS da aynı uygulama kimliği için yeni satır eklemiyordu.
    func requestPermission() {
        if !AXIsProcessTrusted(), let id = Bundle.main.bundleIdentifier {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
            p.arguments = ["reset", "Accessibility", id]
            try? p.run()
            p.waitUntilExit()
        }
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
        NSLog("QuitGuard: ⌘Q koruması etkin")
        return true
    }

    // Ana iş parçacığında çalışır (run loop kaynağı ana döngüde).
    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }

        if type == .flagsChanged {
            if !event.flags.contains(.maskCommand) { cancelHold(); finished = false }
            return Unmanaged.passUnretained(event)
        }

        guard Self.isQ(event) else {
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

    /// Klavye düzeninden bağımsız: fiziksel tuş yerine yazılan harfe bakar (Türkçe F klavyede de çalışır).
    private static func isQ(_ event: CGEvent) -> Bool {
        if let chars = NSEvent(cgEvent: event)?.charactersIgnoringModifiers?.lowercased(), !chars.isEmpty {
            return chars == "q"
        }
        return event.getIntegerValueField(.keyboardEventKeycode) == qKey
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

    /// Uygulamaya standart "çık" komutunu gönderir: ⌘Q ile aynıdır, kaydedilmemiş belge uyarıları da çıkar.
    private func sendQuit(to app: NSRunningApplication) {
        if app.processIdentifier == ProcessInfo.processInfo.processIdentifier {
            NSApp.terminate(nil)
        } else {
            app.terminate()
        }
    }
}
