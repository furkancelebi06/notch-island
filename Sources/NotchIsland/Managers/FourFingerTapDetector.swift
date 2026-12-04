import Foundation

// Trackpad'deki parmakları okumak için macOS'un gizli MultitouchSupport çerçevesini kullanır.
// Ek izin gerektirmez. Çerçeve bulunamazsa algılayıcı sessizce devre dışı kalır.

private typealias MTDevice = UnsafeMutableRawPointer
private typealias MTContactCallback = @convention(c) (MTDevice?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
private typealias MTDeviceCreateListFn = @convention(c) () -> Unmanaged<CFMutableArray>?
private typealias MTRegisterCallbackFn = @convention(c) (MTDevice?, MTContactCallback?) -> Void
private typealias MTDeviceStartFn = @convention(c) (MTDevice?, Int32) -> Void

private let contactCallback: MTContactCallback = { _, touches, count, timestamp, _ in
    FourFingerTapDetector.shared.handle(touches: touches, count: Int(count), time: timestamp)
    return 0
}

/// Trackpad'e dört parmakla kısa bir dokunuşu (ya da basışı) algılar.
final class FourFingerTapDetector {
    static let shared = FourFingerTapDetector()

    /// Ana iş parçacığında çağrılır.
    var onTap: (() -> Void)?
    var isEnabled = true

    // Ayarlar: dokunuş en fazla bu kadar sürebilir ve parmaklar bu kadar kayabilir (0...1 trackpad boyu).
    private let maxTapDuration = 0.5
    private let maxGestureDuration = 0.9
    private let maxDrift: Float = 0.05

    /// MTTouch yapısı: kare başına parmak kaydı 96 bayt, normalize konum 32. bayttan başlar.
    private let touchStride = 96
    private let positionOffset = 32

    private var devices: CFMutableArray?
    private let lock = NSLock()

    private var gestureStart: Double?
    private var fourStart: Double?
    private var maxCount = 0
    private var origin: (x: Float, y: Float)?
    private var drift: Float = 0

    private init() {}

    @discardableResult
    func start() -> Bool {
        guard devices == nil,
              let handle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW),
              let createSym = dlsym(handle, "MTDeviceCreateList"),
              let registerSym = dlsym(handle, "MTRegisterContactFrameCallback"),
              let startSym = dlsym(handle, "MTDeviceStart")
        else { return false }

        let createList = unsafeBitCast(createSym, to: MTDeviceCreateListFn.self)
        let register = unsafeBitCast(registerSym, to: MTRegisterCallbackFn.self)
        let startDevice = unsafeBitCast(startSym, to: MTDeviceStartFn.self)

        guard let list = createList()?.takeRetainedValue() else { return false }
        devices = list
        for i in 0..<CFArrayGetCount(list) {
            guard let raw = CFArrayGetValueAtIndex(list, i) else { continue }
            let device = UnsafeMutableRawPointer(mutating: raw)
            register(device, contactCallback)
            startDevice(device, 0)
        }
        return CFArrayGetCount(list) > 0
    }

    fileprivate func handle(touches: UnsafeMutableRawPointer?, count: Int, time: Double) {
        lock.lock(); defer { lock.unlock() }

        if count == 0 {
            if let g = gestureStart, let f = fourStart,
               maxCount == 4, time - f <= maxTapDuration, time - g <= maxGestureDuration, drift <= maxDrift {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.isEnabled else { return }
                    self.onTap?()
                }
            }
            reset()
            return
        }

        if gestureStart == nil { gestureStart = time }
        maxCount = max(maxCount, count)

        guard count == 4, let touches else { return }
        if fourStart == nil { fourStart = time }

        var sx: Float = 0, sy: Float = 0
        for i in 0..<4 {
            let base = i * touchStride + positionOffset
            sx += touches.load(fromByteOffset: base, as: Float.self)
            sy += touches.load(fromByteOffset: base + 4, as: Float.self)
        }
        let c = (x: sx / 4, y: sy / 4)
        if let o = origin {
            drift = max(drift, hypot(c.x - o.x, c.y - o.y))
        } else {
            origin = c
        }
    }

    private func reset() {
        gestureStart = nil
        fourStart = nil
        maxCount = 0
        origin = nil
        drift = 0
    }
}
