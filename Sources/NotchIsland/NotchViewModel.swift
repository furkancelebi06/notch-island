import AppKit
import SwiftUI
import Combine

enum NotchTab: String, CaseIterable, Identifiable {
    case home, system, timer, camera
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .system: return "cpu"
        case .timer: return "timer"
        case .camera: return "camera.fill"
        }
    }

    var title: String {
        switch self {
        case .home: return "Ana sayfa"
        case .system: return "Sistem"
        case .timer: return "Zamanlayıcı"
        case .camera: return "Ayna"
        }
    }
}

/// Çentik kapalıyken yanlarda gösterilen küçük etkinlik.
enum PeekActivity: Equatable {
    case none, charging, volume, brightness, timerDone, timerRunning, music, colorPicked
}

final class NotchViewModel: ObservableObject {
    @Published var isExpanded = false
    @Published var tab: NotchTab = .home
    @Published var transient: PeekActivity = .none
    @Published var notchSize = CGSize(width: 185, height: 32)
    @Published var pickedColor: NSColor = .white
    @Published var pickedHex = ""

    let expandedSize = CGSize(width: 620, height: 224)
    let peekSide: CGFloat = 72
    let closedFlare: CGFloat = 6

    let music = MusicManager()
    let battery = BatteryManager()
    let levels = SystemLevelsManager()
    let timer = TimerManager()
    let stats = SystemStatsManager()
    let calendar = CalendarManager()
    let camera = CameraManager()

    private var transientWork: DispatchWorkItem?
    private var bag = Set<AnyCancellable>()

    init() {
        battery.onPlugChange = { [weak self] _ in self?.flash(.charging, duration: 3) }
        levels.onVolumeChange = { [weak self] in self?.flash(.volume, duration: 1.5) }
        levels.onBrightnessChange = { [weak self] in self?.flash(.brightness, duration: 1.5) }
        timer.onFinish = { [weak self] in
            NSSound(named: "Glass")?.play()
            self?.flash(.timerDone, duration: 5)
        }

        // Kamera ve sistem ölçümü yalnızca kendi sekmeleri açıkken çalışsın.
        Publishers.CombineLatest($isExpanded, $tab)
            .sink { [weak self] expanded, tab in
                if expanded && tab == .camera { self?.camera.start() } else { self?.camera.stop() }
                if expanded && tab == .system { self?.stats.start() } else { self?.stats.stop() }
            }
            .store(in: &bag)

        // Alt yöneticilerdeki değişiklikler çentik boyutunu etkiler.
        let children: [AnyPublisher<Void, Never>] = [
            music.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            timer.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
        ]
        Publishers.MergeMany(children)
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &bag)
    }

    var peek: PeekActivity {
        if transient != .none { return transient }
        if timer.isRunning { return .timerRunning }
        if music.isPlaying { return .music }
        return .none
    }

    var closedSize: CGSize {
        if peek == .none {
            return CGSize(width: notchSize.width + closedFlare * 2, height: notchSize.height)
        }
        return CGSize(width: notchSize.width + peekSide * 2 + closedFlare * 2, height: notchSize.height)
    }

    var currentSize: CGSize { isExpanded ? expandedSize : closedSize }

    // MARK: Dairesel menü eylemleri

    func perform(_ action: RadialAction) {
        switch action {
        case .next: music.next()
        case .previous: music.previous()
        case .screenshot:
            let url = URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app")
            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        case .folder:
            if let url = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first {
                NSWorkspace.shared.open(url)
            }
        case .colorPicker:
            NSColorSampler().show { [weak self] color in
                guard let self, let c = color?.usingColorSpace(.sRGB) else { return }
                let hex = String(format: "#%02X%02X%02X",
                                 Int((c.redComponent * 255).rounded()),
                                 Int((c.greenComponent * 255).rounded()),
                                 Int((c.blueComponent * 255).rounded()))
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(hex, forType: .string)
                self.pickedColor = c
                self.pickedHex = hex
                self.flash(.colorPicked, duration: 3)
            }
        }
    }

    func flash(_ activity: PeekActivity, duration: Double) {
        transientWork?.cancel()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { transient = activity }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { self?.transient = .none }
        }
        transientWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }
}
