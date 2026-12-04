import AppKit
import SwiftUI
import Combine

/// Çentiğin üstünde duran, kenarlıksız ve şeffaf panel.
final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// macOS pencereleri menü çubuğunun altına iter; çentiğe oturabilmek için bunu kapatıyoruz.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Pencere odakta olmasa bile ilk tıklamanın butonlara gitmesini sağlar.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class NotchController {
    let vm = NotchViewModel()
    private let panel: NotchPanel
    private let windowSize = CGSize(width: 760, height: 320)
    private var monitors: [Any] = []
    private var expandWork: DispatchWorkItem?
    private var collapseWork: DispatchWorkItem?
    private(set) var radialMenu: RadialMenuController!
    private var fourFingerSub: AnyCancellable?
    private var debugPinned = false

    init() {
        panel = NotchPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovable = false
        panel.isFloatingPanel = true
        // isFloatingPanel seviyeyi sıfırladığı için seviye ondan SONRA ayarlanmalı.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = true
        panel.acceptsMouseMovedEvents = true

        let host = FirstMouseHostingView(rootView: NotchRootView(vm: vm))
        host.sizingOptions = []
        panel.contentView = host

        position()
        panel.orderFrontRegardless()

        // Trackpad'e dört parmakla dokununca imlecin yanında kısayol menüsü açılır.
        radialMenu = RadialMenuController { [weak vm] action in vm?.perform(action) }
        let detector = FourFingerTapDetector.shared
        detector.isEnabled = vm.settings.fourFingerMenu
        fourFingerSub = vm.settings.$fourFingerMenu.sink { detector.isEnabled = $0 }
        detector.onTap = { [weak self] in self?.radialMenu.toggle() }
        detector.start()

        // Geliştirme için: NOTCH_DEBUG_TAB=system gibi bir ortam değişkeniyle ada o sekmede açık başlar.
        if let t = ProcessInfo.processInfo.environment["NOTCH_DEBUG_TAB"], let tab = NotchTab(rawValue: t) {
            debugPinned = true
            vm.tab = tab
            setExpanded(true)
        }
        if ProcessInfo.processInfo.environment["NOTCH_DEBUG_SETTINGS"] != nil {
            DispatchQueue.main.async { SettingsWindowController.shared.show() }
        }

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main
        ) { [weak self] _ in self?.position() }

        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] e in
            self?.handleMouse(dragging: e.type == .leftMouseDragged)
        }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in
            self?.handleMouse(dragging: e.type == .leftMouseDragged)
            return e
        }) { monitors.append(l) }
    }

    /// Çentikli ekranı (yoksa ana ekranı) bulur.
    private var screen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main
    }

    private func position() {
        guard let s = screen else { return }
        if s.safeAreaInsets.top > 0,
           let left = s.auxiliaryTopLeftArea,
           let right = s.auxiliaryTopRightArea {
            vm.notchSize = CGSize(width: s.frame.width - left.width - right.width,
                                  height: s.safeAreaInsets.top)
        } else {
            vm.notchSize = CGSize(width: 180, height: max(24, s.frame.maxY - s.visibleFrame.maxY))
        }
        let frame = NSRect(x: s.frame.midX - windowSize.width / 2,
                           y: s.frame.maxY - windowSize.height,
                           width: windowSize.width,
                           height: windowSize.height)
        panel.setFrame(frame, display: true)
    }

    private func handleMouse(dragging: Bool) {
        if debugPinned { return }
        guard let s = screen else { return }
        let p = NSEvent.mouseLocation
        let size = vm.currentSize
        let rect = CGRect(x: s.frame.midX - size.width / 2,
                          y: s.frame.maxY - size.height,
                          width: size.width,
                          height: size.height).insetBy(dx: -6, dy: -6)

        if rect.contains(p) {
            collapseWork?.cancel(); collapseWork = nil
            if !vm.isExpanded && expandWork == nil {
                let w = DispatchWorkItem { [weak self] in
                    self?.expandWork = nil
                    self?.setExpanded(true)
                }
                expandWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + (dragging ? 0.05 : 0.15), execute: w)
            }
        } else {
            expandWork?.cancel(); expandWork = nil
            if vm.isExpanded && collapseWork == nil {
                let w = DispatchWorkItem { [weak self] in
                    self?.collapseWork = nil
                    self?.setExpanded(false)
                }
                collapseWork = w
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: w)
            }
        }
    }

    private func setExpanded(_ expanded: Bool) {
        guard vm.isExpanded != expanded else { return }
        panel.ignoresMouseEvents = !expanded
        if expanded {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
            vm.isExpanded = expanded
        }
    }
}
