import AppKit
import SwiftUI

// MARK: - Eylemler

enum RadialAction: Int, CaseIterable, Identifiable {
    case next, screenshot, folder, colorPicker, previous
    var id: Int { rawValue }

    /// Dilimin ortasının açısı (derece, 0 = sağ, saat yönünde artar).
    var angle: Double { -90 + Double(rawValue) * 72 }

    var icon: String {
        switch self {
        case .next: return "forward.fill"
        case .screenshot: return "camera.viewfinder"
        case .folder: return "folder.fill"
        case .colorPicker: return "eyedropper"
        case .previous: return "backward.fill"
        }
    }

    var title: String {
        switch self {
        case .next: return "Sonraki şarkı"
        case .screenshot: return "Ekran görüntüsü"
        case .folder: return "İndirilenler"
        case .colorPicker: return "Renk seç"
        case .previous: return "Önceki şarkı"
        }
    }

    static let sliceWidth: Double = 72
}

final class RadialMenuModel: ObservableObject {
    @Published var selection: RadialAction?
    @Published var visible = false
}

// MARK: - Panel ve denetleyici

private final class RadialPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// İmlecin olduğu yerde açılan dairesel kısayol menüsü.
final class RadialMenuController {
    static let diameter: CGFloat = 250
    static let deadZone: CGFloat = 34

    private let model = RadialMenuModel()
    private let panel: RadialPanel
    private let perform: (RadialAction) -> Void
    private var monitors: [Any] = []
    private var closeWork: DispatchWorkItem?

    var isOpen: Bool { model.visible }

    init(perform: @escaping (RadialAction) -> Void) {
        self.perform = perform
        let side = Self.diameter + 40
        panel = RadialPanel(contentRect: NSRect(x: 0, y: 0, width: side, height: side),
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isFloatingPanel = true
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true

        let host = FirstMouseHostingView(rootView: RadialMenuView(model: model))
        host.sizingOptions = []
        panel.contentView = host
    }

    func toggle() { isOpen ? close() : open() }

    func open() {
        closeWork?.cancel(); closeWork = nil
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let side = panel.frame.width
        var origin = CGPoint(x: mouse.x - side / 2, y: mouse.y - side / 2)
        if let vf = screen?.visibleFrame {
            origin.x = min(max(origin.x, vf.minX), vf.maxX - side)
            origin.y = min(max(origin.y, vf.minY), vf.maxY - side)
        }
        panel.setFrameOrigin(origin)

        model.selection = nil
        panel.alphaValue = 1
        panel.makeKeyAndOrderFront(nil)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.72)) { model.visible = true }
        installMonitors()
        updateSelection(at: mouse)
    }

    func close() {
        guard model.visible else { return }
        removeMonitors()
        withAnimation(.easeOut(duration: 0.15)) { model.visible = false }
        let w = DispatchWorkItem { [weak self] in self?.panel.orderOut(nil) }
        closeWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16, execute: w)
    }

    private func choose(_ action: RadialAction) {
        close()
        // Menü ekrandan kalktıktan sonra çalıştır (ekran görüntüsüne / renk seçiciye karışmasın).
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [perform] in perform(action) }
    }

    // MARK: Fare ve klavye

    private func installMonitors() {
        removeMonitors()
        let move: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let m = NSEvent.addGlobalMonitorForEvents(matching: move, handler: { [weak self] _ in
            self?.updateSelection(at: NSEvent.mouseLocation)
        }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: move, handler: { [weak self] e in
            self?.updateSelection(at: NSEvent.mouseLocation); return e
        }) { monitors.append(m) }

        // Menünün içine tıklama: seçili eylemi çalıştır, ortaya tıklama: kapat.
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] e in
            guard let self else { return e }
            if e.type == .leftMouseDown, let a = self.action(at: NSEvent.mouseLocation) {
                self.choose(a)
            } else {
                self.close()
            }
            return nil
        }) { monitors.append(m) }

        // Başka bir yere tıklama menüyü kapatır.
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: { [weak self] _ in
            self?.close()
        }) { monitors.append(m) }

        if let m = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] e in
            guard let self else { return e }
            switch e.keyCode {
            case 53: self.close(); return nil                                  // Esc
            case 36, 76:                                                       // Return / Enter
                if let a = self.model.selection { self.choose(a) } else { self.close() }
                return nil
            default: return e
            }
        }) { monitors.append(m) }
    }

    private func removeMonitors() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }

    private func updateSelection(at point: CGPoint) {
        let a = action(at: point)
        if a != model.selection {
            withAnimation(.easeOut(duration: 0.12)) { model.selection = a }
            if a != nil { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        }
    }

    /// İmlecin yönüne göre dilimi bulur; ortadaki boşlukta ya da menünün çok dışındaysa nil.
    private func action(at point: CGPoint) -> RadialAction? {
        let f = panel.frame
        let dx = point.x - f.midX
        let dy = f.midY - point.y                       // SwiftUI gibi aşağı doğru pozitif
        let dist = hypot(dx, dy)
        guard dist > Self.deadZone, dist < Self.diameter else { return nil }
        let deg = atan2(dy, dx) * 180 / .pi
        return RadialAction.allCases.first { a in
            var diff = (deg - a.angle).truncatingRemainder(dividingBy: 360)
            if diff > 180 { diff -= 360 }
            if diff < -180 { diff += 360 }
            return abs(diff) <= RadialAction.sliceWidth / 2
        }
    }
}

// MARK: - Görünüm

struct RadialMenuView: View {
    @ObservedObject var model: RadialMenuModel
    private let d = RadialMenuController.diameter
    private var iconRadius: CGFloat { d * 0.35 }

    var body: some View {
        ZStack {
            ZStack {
                RadialBackground()

                if let s = model.selection {
                    Wedge(center: s.angle, width: RadialAction.sliceWidth, inner: 0.22)
                        .fill(Color.white.opacity(0.12))
                }

                ForEach(RadialAction.allCases) { a in
                    Divider(angle: a.angle + RadialAction.sliceWidth / 2, inner: 0.22)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                }

                ForEach(RadialAction.allCases) { a in
                    let rad = a.angle * .pi / 180
                    let selected = model.selection == a
                    Image(systemName: a.icon)
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(selected ? Color.accentColor : Color.white.opacity(0.14)))
                        .scaleEffect(selected ? 1.12 : 1)
                        .offset(x: iconRadius * cos(rad), y: iconRadius * sin(rad))
                }

                Circle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: d * 0.27, height: d * 0.27)
                    .overlay(
                        Text(model.selection?.title ?? "Kısayollar")
                            .font(.system(size: 10, weight: .semibold))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white.opacity(0.85))
                            .padding(6)
                    )

                Circle().strokeBorder(Color.white.opacity(0.15), lineWidth: 1)
            }
            .frame(width: d, height: d)
            .clipShape(Circle())
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
            .scaleEffect(model.visible ? 1 : 0.6)
            .opacity(model.visible ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
    }
}

/// Merkezden dışa doğru bir pasta dilimi (iç boşluk bırakarak).
private struct Wedge: Shape {
    var center: Double
    var width: Double
    var inner: CGFloat

    var animatableData: Double {
        get { center }
        set { center = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        p.addArc(center: c, radius: r, startAngle: .degrees(center - width / 2),
                 endAngle: .degrees(center + width / 2), clockwise: false)
        p.addArc(center: c, radius: r * inner, startAngle: .degrees(center + width / 2),
                 endAngle: .degrees(center - width / 2), clockwise: true)
        p.closeSubpath()
        return p
    }
}

private struct Divider: Shape {
    var angle: Double
    var inner: CGFloat

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        let rad = angle * .pi / 180
        var p = Path()
        p.move(to: CGPoint(x: c.x + r * inner * cos(rad), y: c.y + r * inner * sin(rad)))
        p.addLine(to: CGPoint(x: c.x + r * cos(rad), y: c.y + r * sin(rad)))
        return p
    }
}

private struct RadialBackground: View {
    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), AppSettings.shared.glass {
            Color.clear.glassEffect(.regular.tint(Color.black.opacity(0.2)), in: Circle())
        } else {
            fallback
        }
        #else
        fallback
        #endif
    }

    private var fallback: some View {
        ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle().fill(Color.black.opacity(0.25))
        }
    }
}
