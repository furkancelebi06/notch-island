import AppKit
import SwiftUI

/// Kullanıcının adada neleri görmek istediği. UserDefaults'ta saklanır.
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private let d = UserDefaults.standard

    // Sekmeler / bölümler
    @Published var showMusic: Bool { didSet { save(showMusic, "showMusic") } }
    @Published var showCalendar: Bool { didSet { save(showCalendar, "showCalendar") } }
    @Published var showSliders: Bool { didSet { save(showSliders, "showSliders") } }
    @Published var showSystem: Bool { didSet { save(showSystem, "showSystem") } }
    @Published var showTimer: Bool { didSet { save(showTimer, "showTimer") } }
    @Published var showDevices: Bool { didSet { save(showDevices, "showDevices") } }
    @Published var showCamera: Bool { didSet { save(showCamera, "showCamera") } }

    // Kapalıyken çentiğin yanında görünenler
    @Published var peekMusic: Bool { didSet { save(peekMusic, "peekMusic") } }
    @Published var peekLevels: Bool { didSet { save(peekLevels, "peekLevels") } }
    @Published var peekTimer: Bool { didSet { save(peekTimer, "peekTimer") } }
    @Published var peekCharging: Bool { didSet { save(peekCharging, "peekCharging") } }

    // Görünüm ve davranış
    @Published var glass: Bool { didSet { save(glass, "glass") } }
    @Published var fourFingerMenu: Bool { didSet { save(fourFingerMenu, "fourFingerMenu") } }
    @Published var quitGuard: Bool { didSet { save(quitGuard, "quitGuard") } }
    @Published var quitHoldSeconds: Double { didSet { d.set(quitHoldSeconds, forKey: "quitHoldSeconds") } }

    private init() {
        func b(_ key: String, _ def: Bool) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? def }
        showMusic = b("showMusic", true)
        showCalendar = b("showCalendar", true)
        showSliders = b("showSliders", true)
        showSystem = b("showSystem", true)
        showTimer = b("showTimer", true)
        showDevices = b("showDevices", true)
        showCamera = b("showCamera", true)
        peekMusic = b("peekMusic", true)
        peekLevels = b("peekLevels", true)
        peekTimer = b("peekTimer", true)
        peekCharging = b("peekCharging", false)
        glass = b("glass", true)
        fourFingerMenu = b("fourFingerMenu", true)
        quitGuard = b("quitGuard", true)
        quitHoldSeconds = UserDefaults.standard.object(forKey: "quitHoldSeconds") as? Double ?? 3
    }

    private func save(_ v: Bool, _ key: String) { d.set(v, forKey: key) }

    var showHome: Bool { showMusic || showCalendar || showSliders }

    static var glassSupported: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }
}

// MARK: - Ayarlar penceresi

final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    func show() {
        if window == nil {
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 560),
                             styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Notch Island Ayarları"
            w.titlebarAppearsTransparent = true
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: SettingsView(settings: .shared, quit: .shared))
            w.center()
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}

struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var quit: QuitGuard

    var body: some View {
        Form {
            Section {
                Toggle(isOn: $settings.showMusic) { label("Müzik", "music.note", "Spotify, Apple Music, YouTube Music ve diğerleri") }
                Toggle(isOn: $settings.showCalendar) { label("Takvim", "calendar", nil) }
                Toggle(isOn: $settings.showSliders) { label("Ses ve parlaklık", "slider.horizontal.3", "Ekran, klavye ışığı, harici ekran ve ses") }
                Toggle(isOn: $settings.showSystem) { label("CPU / GPU", "cpu", nil) }
                Toggle(isOn: $settings.showTimer) { label("Zamanlayıcı ve kronometre", "timer", nil) }
                Toggle(isOn: $settings.showDevices) { label("Cihaz pilleri", "airpods", "Mac, AirPods, Magic Mouse/Keyboard") }
                Toggle(isOn: $settings.showCamera) { label("Ayna (kamera)", "camera.fill", nil) }
            } header: {
                Text("Adada görünenler")
            }

            Section {
                Toggle("Çalan şarkı", isOn: $settings.peekMusic)
                Toggle("Ses ve parlaklık değişince", isOn: $settings.peekLevels)
                Toggle("Zamanlayıcı ve kronometre", isOn: $settings.peekTimer)
                Toggle("Şarj kablosu takılınca", isOn: $settings.peekCharging)
            } header: {
                Text("Kapalıyken çentiğin yanında")
            }

            Section {
                Toggle(isOn: $settings.glass) {
                    label("Liquid Glass görünüm", "drop.fill",
                          AppSettings.glassSupported ? "Açılan ada cam gibi görünür" : "macOS 26 Tahoe gerekir")
                }
                .disabled(!AppSettings.glassSupported)
                Toggle(isOn: $settings.fourFingerMenu) {
                    label("Dört parmak kısayol menüsü", "hand.raised.fingers.spread.fill", "Trackpad'e dört parmakla dokun")
                }
            } header: {
                Text("Görünüm ve hareketler")
            }

            Section {
                Toggle(isOn: $settings.quitGuard) {
                    label("Yanlışlıkla ⌘Q'yu engelle", "hand.raised.fill",
                          "Uygulamadan çıkmak için ⌘Q'ya basılı tutman gerekir")
                }
                if settings.quitGuard {
                    HStack {
                        Text("Basılı tutma süresi")
                        Spacer()
                        Picker("", selection: $settings.quitHoldSeconds) {
                            ForEach([1.0, 2.0, 3.0, 4.0, 5.0], id: \.self) { Text("\(Int($0)) sn").tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 90)
                    }
                    if !quit.trusted {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Bunun için Erişilebilirlik izni gerekiyor.")
                                .foregroundStyle(.orange)
                            Text("Listede Notch Island açık görünse bile bu düğmeye bas: eski sürümden kalan kayıt silinip yenisi istenir.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Button("İzin ver…") { quit.requestPermission() }
                        }
                    }
                }
            } header: {
                Text("Güvenlik")
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 560)
    }

    private func label(_ title: String, _ icon: String, _ sub: String?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .frame(width: 20)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                if let sub {
                    Text(sub).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
