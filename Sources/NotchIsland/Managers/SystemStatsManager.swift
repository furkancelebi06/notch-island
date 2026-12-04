import Foundation
import IOKit

/// CPU, GPU ve bellek kullanımını saniyede bir okur. Yalnızca sekme açıkken çalışır.
final class SystemStatsManager: ObservableObject {
    @Published private(set) var cpu: Double = 0            // 0...1
    @Published private(set) var cores: [Double] = []       // çekirdek başına 0...1
    @Published private(set) var gpu: Double? = nil         // 0...1, okunamazsa nil
    @Published private(set) var memoryUsed: UInt64 = 0     // bayt
    let memoryTotal = ProcessInfo.processInfo.physicalMemory
    @Published private(set) var cpuHistory: [Double] = []
    @Published private(set) var gpuHistory: [Double] = []

    let historyLength = 60
    private var timer: Timer?
    private var prevTicks: [(busy: UInt32, total: UInt32)] = []

    var memoryRatio: Double {
        memoryTotal > 0 ? min(1, Double(memoryUsed) / Double(memoryTotal)) : 0
    }

    func start() {
        guard timer == nil else { return }
        sample()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.sample() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func sample() {
        if let c = readCPU() {
            cores = c.cores
            cpu = c.total
            push(c.total, into: &cpuHistory)
        }
        gpu = readGPU()
        push(gpu ?? 0, into: &gpuHistory)
        if let m = readMemory() { memoryUsed = m }
    }

    private func push(_ v: Double, into arr: inout [Double]) {
        arr.append(v)
        if arr.count > historyLength { arr.removeFirst(arr.count - historyLength) }
    }

    // MARK: CPU

    private func readCPU() -> (total: Double, cores: [Double])? {
        var cpuCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO,
                                  &cpuCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info),
                          vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }

        var ticks: [(busy: UInt32, total: UInt32)] = []
        for i in 0..<Int(cpuCount) {
            let base = Int(CPU_STATE_MAX) * i
            let user = UInt32(bitPattern: info[base + Int(CPU_STATE_USER)])
            let sys  = UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)])
            let nice = UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            let idle = UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)])
            let busy = user &+ sys &+ nice
            ticks.append((busy, busy &+ idle))
        }

        defer { prevTicks = ticks }
        guard prevTicks.count == ticks.count else { return nil }   // ilk ölçüm: fark yok

        var perCore: [Double] = []
        var busySum = 0.0, totalSum = 0.0
        for (now, old) in zip(ticks, prevTicks) {
            let b = Double(now.busy &- old.busy)
            let t = Double(now.total &- old.total)
            perCore.append(t > 0 ? b / t : 0)
            busySum += b; totalSum += t
        }
        return (totalSum > 0 ? busySum / totalSum : 0, perCore)
    }

    // MARK: GPU

    /// Apple Silicon'da GPU sürücüsü "Device Utilization %" değerini IORegistry'de yayınlar.
    private func readGPU() -> Double? {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"),
                                           &iter) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iter) }

        var best: Double?
        while true {
            let service = IOIteratorNext(iter)
            if service == 0 { break }
            defer { IOObjectRelease(service) }
            guard let prop = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString,
                                                             kCFAllocatorDefault, 0)?.takeRetainedValue(),
                  let stats = prop as? [String: Any],
                  let util = (stats["Device Utilization %"] as? NSNumber)?.doubleValue
            else { continue }
            best = max(best ?? 0, util / 100)
        }
        return best.map { min(1, max(0, $0)) }
    }

    // MARK: Bellek

    /// Etkinlik Monitörü'ndeki "Kullanılan Bellek" ile aynı hesap: uygulama + kalıcı + sıkıştırılmış.
    private func readMemory() -> UInt64? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return nil }
        let page = UInt64(vm_kernel_page_size)
        let internalPages = UInt64(stats.internal_page_count), purgeable = UInt64(stats.purgeable_count)
        let app = internalPages > purgeable ? internalPages - purgeable : 0
        return (app + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)) * page
    }
}
