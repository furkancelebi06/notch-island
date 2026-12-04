import Foundation
import IOKit
import IOKit.ps

/// Mac'in ve bağlı aygıtların (AirPods, Magic Mouse/Keyboard/Trackpad) pil seviyeleri.
final class DevicesManager: ObservableObject {
    struct Item: Identifiable, Equatable {
        var id: String
        var name: String
        var icon: String
        var level: Int
        var charging = false
    }

    @Published private(set) var items: [Item] = []
    @Published private(set) var loading = false

    private let queue = DispatchQueue(label: "notch.devices", qos: .utility)
    private var timer: Timer?

    func start() {
        refresh()
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func stop() {
        timer?.invalidate(); timer = nil
    }

    func refresh() {
        guard !loading else { return }
        loading = items.isEmpty
        queue.async { [weak self] in
            var all: [Item] = []
            all += Self.macBattery()
            let hid = Self.hidAccessories()
            all += hid
            all += Self.bluetoothDevices(excluding: Set(hid.map(\.name)))
            DispatchQueue.main.async {
                self?.loading = false
                if self?.items != all { self?.items = all }
            }
        }
    }

    // MARK: Kaynaklar

    private static func macBattery() -> [Item] {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return [] }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType else { continue }
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let charging = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            return [Item(id: "mac", name: "MacBook", icon: "laptopcomputer",
                         level: max > 0 ? cur * 100 / max : cur, charging: charging)]
        }
        return []
    }

    /// Magic Mouse / Keyboard / Trackpad gibi Apple aksesuarları pil yüzdesini IORegistry'de yayınlar.
    private static func hidAccessories() -> [Item] {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault,
                                           IOServiceMatching("AppleDeviceManagementHIDEventService"),
                                           &iter) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iter) }
        var out: [Item] = []
        while true {
            let s = IOIteratorNext(iter)
            if s == 0 { break }
            defer { IOObjectRelease(s) }
            func prop(_ k: String) -> Any? {
                IORegistryEntryCreateCFProperty(s, k as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            guard let level = (prop("BatteryPercent") as? NSNumber)?.intValue,
                  let name = prop("Product") as? String else { continue }
            let lower = name.lowercased()
            let icon = lower.contains("mouse") ? "magicmouse.fill"
                : lower.contains("trackpad") ? "rectangle.and.hand.point.up.left.fill"
                : "keyboard.fill"
            let charging = (prop("BatteryStatusFlags") as? NSNumber).map { $0.intValue & 0x2 != 0 } ?? false
            out.append(Item(id: "hid-\(name)", name: name, icon: icon, level: level, charging: charging))
        }
        return out
    }

    /// AirPods ve diğer Bluetooth aygıtları: system_profiler yalnızca bağlı olanlar için güncel pil verir.
    private static func bluetoothDevices(excluding: Set<String>) -> [Item] {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        p.arguments = ["SPBluetoothDataType", "-json", "-detailLevel", "basic"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        guard (try? p.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let controllers = root["SPBluetoothDataType"] as? [[String: Any]] else { return [] }

        func percent(_ v: Any?) -> Int? {
            guard let s = v as? String else { return nil }
            return Int(s.filter(\.isNumber))
        }

        var out: [Item] = []
        for c in controllers {
            guard let connected = c["device_connected"] as? [[String: Any]] else { continue }
            for entry in connected {
                for (name, value) in entry {
                    guard let info = value as? [String: Any], !excluding.contains(name) else { continue }
                    let minor = (info["device_minorType"] as? String ?? "").lowercased()
                    let isBuds = minor.contains("headphone") || minor.contains("headset")
                        || name.lowercased().contains("airpods")
                    let left = percent(info["device_batteryLevelLeft"])
                    let right = percent(info["device_batteryLevelRight"])
                    let main = percent(info["device_batteryLevelMain"])
                    let box = percent(info["device_batteryLevelCase"])

                    if let l = left ?? right {
                        let buds = min(l, right ?? l)
                        out.append(Item(id: "bt-\(name)", name: name,
                                        icon: name.lowercased().contains("max") ? "airpodsmax" : "airpods",
                                        level: buds))
                        if let box, box > 0 {
                            out.append(Item(id: "bt-\(name)-case", name: "Kutu", icon: "airpods.chargingcase.fill", level: box))
                        }
                    } else if let m = main {
                        let icon = isBuds ? "headphones"
                            : minor.contains("mouse") ? "computermouse.fill"
                            : minor.contains("keyboard") ? "keyboard.fill"
                            : minor.contains("gamepad") ? "gamecontroller.fill"
                            : "dot.radiowaves.left.and.right"
                        out.append(Item(id: "bt-\(name)", name: name, icon: icon, level: m))
                    }
                }
            }
        }
        return out
    }
}
