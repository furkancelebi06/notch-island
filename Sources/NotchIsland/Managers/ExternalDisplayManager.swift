import AppKit
import IOKit

/// Harici ekranların parlaklığını DDC/CI ile (monitörün kendi ayarı) değiştirir. Apple Silicon içindir.
final class ExternalDisplayManager: ObservableObject {
    struct Display: Identifiable {
        let id: Int
        let name: String
        fileprivate let service: CFTypeRef
        var brightness: Double      // 0...1
    }

    @Published private(set) var displays: [Display] = []

    private typealias CreateFn = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    private typealias WriteFn = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    private typealias ReadFn = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    private var create: CreateFn?
    private var write: WriteFn?
    private var read: ReadFn?

    private let queue = DispatchQueue(label: "notch.ddc", qos: .userInitiated)
    private var pending: [Int: Double] = [:]
    private var writing = false

    init() {
        let h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
        if let s = dlsym(h, "IOAVServiceCreateWithService") { create = unsafeBitCast(s, to: CreateFn.self) }
        if let s = dlsym(h, "IOAVServiceWriteI2C") { write = unsafeBitCast(s, to: WriteFn.self) }
        if let s = dlsym(h, "IOAVServiceReadI2C") { read = unsafeBitCast(s, to: ReadFn.self) }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self?.scan() }
        }
        scan()
    }

    func scan() {
        guard let create else { return }
        let names = NSScreen.screens
            .filter { ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)
                .map { CGDisplayIsBuiltin($0.uint32Value) == 0 } ?? false }
            .map(\.localizedName)

        queue.async { [weak self] in
            guard let self else { return }
            var found: [Display] = []
            var iter: io_iterator_t = 0
            guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"),
                                               &iter) == KERN_SUCCESS else { return }
            defer { IOObjectRelease(iter) }
            while true {
                let s = IOIteratorNext(iter)
                if s == 0 { break }
                defer { IOObjectRelease(s) }
                let loc = IORegistryEntryCreateCFProperty(s, "Location" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? String
                guard loc == "External", let svc = create(kCFAllocatorDefault, s)?.takeRetainedValue() else { continue }
                let i = found.count
                let key = "ddcBrightness.\(i)"
                let saved = UserDefaults.standard.object(forKey: key) as? Double ?? 0.5
                let current = self.readBrightness(svc) ?? saved
                let name = i < names.count ? names[i] : "Harici ekran \(i + 1)"
                found.append(Display(id: i, name: name, service: svc, brightness: current))
            }
            DispatchQueue.main.async { self.displays = found }
        }
    }

    func setBrightness(_ value: Double, for id: Int) {
        guard let idx = displays.firstIndex(where: { $0.id == id }) else { return }
        let v = min(1, max(0, value))
        displays[idx].brightness = v
        UserDefaults.standard.set(v, forKey: "ddcBrightness.\(id)")
        pending[id] = v
        flush()
    }

    /// Monitörler DDC komutlarını yavaş işler: sürüklerken yalnızca son değeri gönder.
    private func flush() {
        guard !writing, let (id, v) = pending.first,
              let display = displays.first(where: { $0.id == id }) else { return }
        pending[id] = nil
        writing = true
        let svc = display.service
        queue.async { [weak self] in
            self?.writeBrightness(svc, value: UInt16((v * 100).rounded()))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                self?.writing = false
                self?.flush()
            }
        }
    }

    // MARK: DDC

    private func writeBrightness(_ svc: CFTypeRef, value: UInt16) {
        guard let write else { return }
        var packet: [UInt8] = [0x84, 0x03, 0x10, UInt8(value >> 8), UInt8(value & 0xFF), 0]
        packet[5] = checksum(packet, upTo: 5, seed: 0x6E ^ 0x51)
        for _ in 0..<2 {   // bazı monitörler ilk komutu kaçırıyor
            usleep(10_000)
            _ = packet.withUnsafeMutableBytes { write(svc, 0x37, 0x51, $0.baseAddress!, UInt32($0.count)) }
        }
    }

    private func readBrightness(_ svc: CFTypeRef) -> Double? {
        guard let write, let read else { return nil }
        var req: [UInt8] = [0x82, 0x01, 0x10, 0]
        req[3] = checksum(req, upTo: 3, seed: 0x6E ^ 0x51)
        for _ in 0..<3 {
            usleep(10_000)
            let w = req.withUnsafeMutableBytes { write(svc, 0x37, 0x51, $0.baseAddress!, UInt32($0.count)) }
            guard w == KERN_SUCCESS else { continue }
            usleep(50_000)
            var reply = [UInt8](repeating: 0, count: 11)
            let r = reply.withUnsafeMutableBytes { read(svc, 0x37, 0x51, $0.baseAddress!, UInt32($0.count)) }
            guard r == KERN_SUCCESS, reply[2] == 0x02, reply[3] == 0x00, reply[4] == 0x10 else { continue }
            let maxV = Double(UInt16(reply[6]) << 8 | UInt16(reply[7]))
            let cur = Double(UInt16(reply[8]) << 8 | UInt16(reply[9]))
            guard maxV > 0 else { continue }
            return min(1, cur / maxV)
        }
        return nil
    }

    private func checksum(_ bytes: [UInt8], upTo end: Int, seed: UInt8) -> UInt8 {
        bytes[0..<end].reduce(seed, ^)
    }
}
