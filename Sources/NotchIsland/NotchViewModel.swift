import AppKit
import SwiftUI
import Combine

enum NotchTab: String, CaseIterable, Identifiable {
    case home, system, timer, devices, camera
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .system: return "cpu"
        case .timer: return "timer"
        case .devices: return "battery.75percent"
        case .camera: return "camera.fill"
        }
    }

    var title: String {
        switch self {
        case .home: return "Ana sayfa"
        case .system: return "Sistem"
        case .timer: return "Zamanlayıcı ve kronometre"
        case .devices: return "Cihaz pilleri"
        case .camera: return "Ayna"
        }
    }
}

/// Çentik kapalıyken yanlarda gösterilen küçük etkinlik.
enum PeekActivity: Equatable {
    case none, charging, volume, brightness, keyboard, timerDone, timerRunning, stopwatch, music, colorPicked, quitHold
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

    let settings = AppSettings.shared
    let quitGuard = QuitGuard.shared
    let music = MusicManager()
    let battery = BatteryManager()
    let levels = SystemLevelsManager()
    let externalDisplays = ExternalDisplayManager()
    let timer = TimerManager()
    let stopwatch = StopwatchManager()
    let stats = SystemStatsManager()
    let devices = DevicesManager()
    let calendar = CalendarManager()
    let camera = CameraManager()

    private var transientWork: DispatchWorkItem?
    private var bag = Set<AnyCancellable>()

    var visibleTabs: [NotchTab] {
        NotchTab.allCases.filter {
            switch $0 {
            case .home: return settings.showHome
            case .system: return settings.showSystem
            case .timer: return settings.showTimer
            case .devices: return settings.showDevices
            case .camera: return settings.showCamera
            }
        }
    }

    init() {
        battery.onPlugChange = { [weak self] _ in
            guard self?.settings.peekCharging == true else { return }
            self?.flash(.charging, duration: 3)
        }
        levels.onVolumeChange = { [weak self] in
            guard self?.settings.peekLevels == true else { return }
            self?.flash(.volume, duration: 1.5)
        }
        levels.onBrightnessChange = { [weak self] in
            guard self?.settings.peekLevels == true else { return }
            self?.flash(.brightness, duration: 1.5)
        }
        timer.onFinish = { [weak self] in
            NSSound(named: "Glass")?.play()
            self?.flash(.timerDone, duration: 5)
        }

        // Kamera, sistem ölçümü ve cihaz pilleri yalnızca kendi sekmeleri açıkken çalışsın.
        Publishers.CombineLatest($isExpanded, $tab)
            .sink { [weak self] expanded, tab in
                guard let self else { return }
                if expanded && tab == .camera && self.settings.showCamera { self.camera.start() } else { self.camera.stop() }
                if expanded && tab == .system { self.stats.start() } else { self.stats.stop() }
                if expanded && tab == .devices { self.devices.start() } else { self.devices.stop() }
            }
            .store(in: &bag)

        // Ada kapanınca ayna sekmesinde kalmasın: yoksa her üzerine gelişte kamera ışığı yanıyordu.
        $isExpanded
            .removeDuplicates()
            .filter { !$0 }
            .sink { [weak self] _ in
                guard let self, self.tab == .camera else { return }
                DispatchQueue.main.async { self.tab = self.visibleTabs.first ?? .home }
            }
            .store(in: &bag)

        // Ayarlarda gizlenen bir sekmede kalınmasın.
        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                guard let self else { return }
                if !self.visibleTabs.contains(self.tab) { self.tab = self.visibleTabs.first ?? .home }
                self.objectWillChange.send()
            }
            .store(in: &bag)

        // ⌘Q koruması: basılı tutarken çentikte ilerleme göster.
        quitGuard.$progress
            .receive(on: DispatchQueue.main)
            .sink { [weak self] p in
                guard let self else { return }
                if p != nil {
                    self.transientWork?.cancel()
                    if self.transient != .quitHold {
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { self.transient = .quitHold }
                    }
                } else if self.transient == .quitHold {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { self.transient = .none }
                }
            }
            .store(in: &bag)
        settings.$quitGuard
            .sink { [weak self] on in self?.quitGuard.setEnabled(on) }
            .store(in: &bag)

        // Alt yöneticilerdeki değişiklikler çentik boyutunu etkiler.
        let children: [AnyPublisher<Void, Never>] = [
            music.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            timer.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
            stopwatch.$isRunning.map { _ in () }.eraseToAnyPublisher(),
        ]
        Publishers.MergeMany(children)
            .sink { [weak self] in self?.objectWillChange.send() }
            .store(in: &bag)
    }

    var peek: PeekActivity {
        if transient != .none { return transient }
        if settings.peekTimer && timer.isRunning { return .timerRunning }
        if settings.peekTimer && stopwatch.isRunning { return .stopwatch }
        if settings.peekMusic && settings.showMusic && music.isPlaying { return .music }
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
        if transient == .quitHold { return }
        transientWork?.cancel()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { transient = activity }
        let work = DispatchWorkItem { [weak self] in
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { self?.transient = .none }
        }
        transientWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }
}
