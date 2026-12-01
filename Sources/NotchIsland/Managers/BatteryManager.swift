import Foundation
import IOKit.ps

/// Pil seviyesini ve şarj kablosunun takılıp çıkarılmasını izler.
final class BatteryManager: ObservableObject {
    @Published var level = 100
    @Published var isCharging = false
    @Published var isPluggedIn = false
    @Published var hasBattery = false

    var onPlugChange: ((Bool) -> Void)?
    private var source: CFRunLoopSource?

    init() {
        update(notify: false)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let callback: IOPowerSourceCallbackType = { ctx in
            guard let ctx else { return }
            Unmanaged<BatteryManager>.fromOpaque(ctx).takeUnretainedValue().update(notify: true)
        }
        if let src = IOPSNotificationCreateRunLoopSource(callback, ctx)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), src, .defaultMode)
            source = src
        }
    }

    private func update(notify: Bool) {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return }

        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
                  (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType
            else { continue }

            hasBattery = true
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            level = max > 0 ? cur * 100 / max : cur
            isCharging = d[kIOPSIsChargingKey] as? Bool ?? false
            let plugged = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let changed = plugged != isPluggedIn
            isPluggedIn = plugged
            if notify && changed { onPlugChange?(plugged) }
        }
    }
}
