import SwiftUI
import Combine

enum NotchTab: String, CaseIterable, Identifiable {
    case home, shelf, timer, camera
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .shelf: return "tray.full.fill"
        case .timer: return "timer"
        case .camera: return "camera.fill"
        }
    }

    var title: String {
        switch self {
        case .home: return "Ana sayfa"
        case .shelf: return "Dosya rafı"
        case .timer: return "Zamanlayıcı"
        case .camera: return "Ayna"
        }
    }
}

/// Çentik kapalıyken yanlarda gösterilen küçük etkinlik.
enum PeekActivity: Equatable {
    case none, charging, volume, brightness, timerDone, timerRunning, music
}

final class NotchViewModel: ObservableObject {
    @Published var isExpanded = false
    @Published var tab: NotchTab = .home
    @Published var transient: PeekActivity = .none
    @Published var notchSize = CGSize(width: 185, height: 32)
    @Published var isDropTargeted = false

    let expandedSize = CGSize(width: 620, height: 224)
    let peekSide: CGFloat = 72
    let closedFlare: CGFloat = 6

    let music = MusicManager()
    let battery = BatteryManager()
    let levels = SystemLevelsManager()
    let timer = TimerManager()
    let shelf = ShelfManager()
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

        // Kamera yalnızca ayna sekmesi açıkken çalışsın.
        Publishers.CombineLatest($isExpanded, $tab)
            .sink { [weak self] expanded, tab in
                if expanded && tab == .camera { self?.camera.start() } else { self?.camera.stop() }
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
