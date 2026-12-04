import SwiftUI
import AppKit

// MARK: - Ana sayfa: müzik + takvim + ses/parlaklık

struct HomeTab: View {
    @ObservedObject var music: MusicManager
    @ObservedObject var calendar: CalendarManager
    @ObservedObject var levels: SystemLevelsManager
    @ObservedObject var displays: ExternalDisplayManager
    @ObservedObject var settings: AppSettings

    private var sliderCount: Int {
        guard settings.showSliders else { return 0 }
        return 1 + (levels.brightnessAvailable ? 1 : 0) + (levels.keyboardAvailable ? 1 : 0) + displays.displays.count
    }

    var body: some View {
        HStack(spacing: 18) {
            if settings.showMusic {
                MusicCard(music: music)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }

            if settings.showMusic && (settings.showCalendar || settings.showSliders) {
                Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1)
            }

            if settings.showCalendar || settings.showSliders {
                VStack(alignment: .leading, spacing: 10) {
                    if settings.showCalendar {
                        CalendarCard(calendar: calendar, maxItems: sliderCount > 2 ? 1 : (settings.showSliders ? 2 : 4))
                    }
                    Spacer(minLength: 0)
                    if settings.showSliders {
                        LevelSliders(levels: levels, displays: displays)
                    }
                }
                .frame(width: settings.showMusic ? 200 : nil)
                .frame(maxWidth: settings.showMusic ? nil : .infinity)
            }
        }
    }
}

struct MusicCard: View {
    @ObservedObject var music: MusicManager

    var body: some View {
        if music.hasTrack {
            HStack(spacing: 14) {
                artwork
                VStack(alignment: .leading, spacing: 3) {
                    Text(music.title)
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    Text(music.artist)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    progress
                    HStack(spacing: 18) {
                        IconButton(systemName: "backward.fill", size: 13) { music.previous() }
                        IconButton(systemName: music.isPlaying ? "pause.fill" : "play.fill", size: 18) { music.playPause() }
                        IconButton(systemName: "forward.fill", size: 13) { music.next() }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        } else if music.permissionDenied {
            VStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(.orange)
                Text("Spotify / Müzik izni gerekiyor")
                    .font(.system(size: 12, weight: .semibold))
                Text("Ayarlar → Gizlilik → Otomasyon'da\nNotch Island altındaki kutuları aç")
                    .font(.system(size: 10))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button("Ayarları aç") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 10) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 26))
                    .foregroundStyle(.secondary)
                Text("Şu an bir şey çalmıyor")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Button("Apple Music") { MusicManager.openApp("com.apple.Music") }
                    Button("Spotify") { MusicManager.openApp("com.spotify.client") }
                }
                .controlSize(.small)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var artwork: some View {
        Group {
            if let art = music.artwork {
                Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
            } else {
                LinearGradient(colors: [.purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
                    .overlay(Image(systemName: "music.note").font(.system(size: 30)))
            }
        }
        .frame(width: 96, height: 96)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .scaleEffect(music.isPlaying ? 1 : 0.92)
        .opacity(music.isPlaying ? 1 : 0.7)
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: music.isPlaying)
        .onTapGesture { music.openSourceApp() }
        .help(music.appName.isEmpty ? "" : "\(music.appName) uygulamasını aç")
    }

    private var progress: some View {
        let ratio = music.duration > 0 ? min(1, music.position / music.duration) : 0
        return VStack(spacing: 3) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(Color.white).frame(width: geo.size.width * ratio)
                }
            }
            .frame(height: 4)
            HStack {
                Text(formatTime(music.position))
                Spacer()
                Text("-" + formatTime(max(0, music.duration - music.position)))
            }
            .font(.system(size: 9, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(.secondary)
        }
        .animation(.linear(duration: 1), value: music.position)
    }
}

struct CalendarCard: View {
    @ObservedObject var calendar: CalendarManager
    var maxItems = 2

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "tr_TR"))))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
            }

            if !calendar.hasAccess {
                Button {
                    calendar.requestAccess()
                } label: {
                    Label("Takvime erişim ver", systemImage: "calendar.badge.plus")
                        .font(.system(size: 11))
                }
                .controlSize(.small)
            } else if calendar.items.isEmpty {
                Text("Yaklaşan etkinlik yok 🎉")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(calendar.items.prefix(maxItems)) { item in
                    HStack(spacing: 8) {
                        Capsule().fill(Color(nsColor: item.color)).frame(width: 3, height: 26)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                            Text(CalendarManager.timeText(for: item))
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { MusicManager.openApp("com.apple.iCal") }
                }
            }
        }
    }
}

struct LevelSliders: View {
    @ObservedObject var levels: SystemLevelsManager
    @ObservedObject var displays: ExternalDisplayManager

    var body: some View {
        VStack(spacing: 6) {
            if levels.brightnessAvailable {
                row(icon: "sun.max.fill", help: "Ekran parlaklığı", value: Binding(
                    get: { Double(levels.brightness) },
                    set: { levels.setBrightness(Float($0)) }))
            }
            ForEach(displays.displays) { d in
                row(icon: "display", help: "\(d.name) parlaklığı", value: Binding(
                    get: { d.brightness },
                    set: { displays.setBrightness($0, for: d.id) }))
            }
            if levels.keyboardAvailable {
                row(icon: "light.max", help: "Klavye ışığı", value: Binding(
                    get: { Double(levels.keyboardBrightness) },
                    set: { levels.setKeyboardBrightness(Float($0)) }))
            }
            row(icon: levels.volumeIcon, help: "Ses", value: Binding(
                get: { Double(levels.muted ? 0 : levels.volume) },
                set: { levels.setVolume(Float($0)) }))
        }
    }

    private func row(icon: String, help: String, value: Binding<Double>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 18)
            CapsuleSlider(value: value)
        }
        .help(help)
    }
}

// MARK: - Sistem: CPU / GPU / bellek

struct SystemTab: View {
    @ObservedObject var stats: SystemStatsManager

    var body: some View {
        HStack(spacing: 18) {
            HStack(spacing: 16) {
                UsageRing(title: "CPU", value: stats.cpu, color: .cyan)
                UsageRing(title: "GPU", value: stats.gpu, color: .purple)
            }
            .frame(maxWidth: .infinity)

            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1)

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    legend("CPU", .cyan)
                    legend("GPU", .purple)
                    Spacer()
                    Text("son \(stats.historyLength) sn")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                }
                ZStack {
                    RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.05))
                    HistoryLine(values: stats.gpuHistory, capacity: stats.historyLength, color: .purple)
                    HistoryLine(values: stats.cpuHistory, capacity: stats.historyLength, color: .cyan)
                }
                .frame(height: 58)

                CoreBars(cores: stats.cores)
                    .frame(height: 18)

                memoryRow
            }
            .frame(width: 250)
        }
    }

    private func legend(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary)
        }
    }

    private var memoryRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "memorychip")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 18)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.15))
                    Capsule().fill(usageColor(stats.memoryRatio, base: .green))
                        .frame(width: geo.size.width * stats.memoryRatio)
                }
            }
            .frame(height: 6)
            Text("\(gb(stats.memoryUsed)) / \(gb(stats.memoryTotal)) GB")
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .fixedSize()
        }
        .animation(.easeInOut(duration: 0.4), value: stats.memoryRatio)
    }

    private func gb(_ bytes: UInt64) -> String {
        String(format: "%.1f", Double(bytes) / 1_073_741_824)
    }
}

/// Yüke göre renk: normalde kendi rengi, yükseldikçe turuncu/kırmızı.
func usageColor(_ v: Double, base: Color) -> Color {
    if v >= 0.85 { return .red }
    if v >= 0.65 { return .orange }
    return base
}

struct UsageRing: View {
    let title: String
    let value: Double?
    let color: Color

    var body: some View {
        let v = value ?? 0
        ZStack {
            Circle().stroke(Color.white.opacity(0.1), lineWidth: 8)
            Circle()
                .trim(from: 0, to: max(0.001, v))
                .stroke(usageColor(v, base: color), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 1) {
                Text(value.map { "%\(Int(($0 * 100).rounded()))" } ?? "—")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 104, height: 104)
        .animation(.easeInOut(duration: 0.5), value: v)
        .help(value == nil ? "\(title) kullanımı okunamadı" : "\(title) kullanımı")
    }
}

struct HistoryLine: View {
    let values: [Double]
    let capacity: Int
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height - 4
            let step = w / CGFloat(max(1, capacity - 1))
            let startX = w - step * CGFloat(max(0, values.count - 1))
            let points = values.enumerated().map { i, v in
                CGPoint(x: startX + step * CGFloat(i), y: 2 + h * (1 - CGFloat(min(1, max(0, v)))))
            }
            if points.count > 1 {
                ZStack {
                    Path { p in
                        p.move(to: CGPoint(x: points[0].x, y: geo.size.height))
                        points.forEach { p.addLine(to: $0) }
                        p.addLine(to: CGPoint(x: points[points.count - 1].x, y: geo.size.height))
                        p.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [color.opacity(0.35), color.opacity(0)],
                                         startPoint: .top, endPoint: .bottom))
                    Path { p in p.addLines(points) }
                        .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

struct CoreBars: View {
    let cores: [Double]

    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(cores.indices, id: \.self) { i in
                GeometryReader { geo in
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.1))
                        RoundedRectangle(cornerRadius: 2)
                            .fill(usageColor(cores[i], base: .cyan))
                            .frame(height: max(2, geo.size.height * cores[i]))
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.4), value: cores)
        .help("Çekirdek başına CPU kullanımı")
    }
}

// MARK: - Zamanlayıcı ve kronometre

struct TimerTab: View {
    @ObservedObject var timer: TimerManager
    @ObservedObject var stopwatch: StopwatchManager
    @AppStorage("timerMode") private var mode = 0

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                modeButton("Zamanlayıcı", 0)
                modeButton("Kronometre", 1)
            }
            .padding(2)
            .background(Capsule().fill(Color.white.opacity(0.06)))
            if mode == 0 {
                CountdownView(timer: timer)
            } else {
                StopwatchView(stopwatch: stopwatch)
            }
        }
    }

    private func modeButton(_ title: String, _ tag: Int) -> some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { mode = tag }
        } label: {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .padding(.horizontal, 10)
                .frame(height: 20)
                .background(Capsule().fill(Color.white.opacity(mode == tag ? 0.18 : 0)))
                .foregroundStyle(mode == tag ? Color.white : Color.gray)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct CountdownView: View {
    @ObservedObject var timer: TimerManager
    private let presets: [Double] = [1, 3, 5, 10, 25, 45]

    var body: some View {
        HStack(spacing: 28) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 8)
                Circle()
                    .trim(from: 0, to: timer.progress)
                    .stroke(Color.orange, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.25), value: timer.progress)
                VStack(spacing: 2) {
                    Text(timer.isActive ? timer.text : "00:00")
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    if timer.isActive {
                        Text(timer.isRunning ? "çalışıyor" : "duraklatıldı")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: 112, height: 112)

            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(64), spacing: 8), count: 3), spacing: 8) {
                    ForEach(presets, id: \.self) { m in
                        Button { timer.start(minutes: m) } label: {
                            Text("\(Int(m)) dk")
                                .font(.system(size: 12, weight: .medium))
                                .frame(width: 64, height: 28)
                                .background(Capsule().fill(Color.white.opacity(0.1)))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 8) {
                    if timer.isActive {
                        roundButton(timer.isRunning ? "pause.fill" : "play.fill", color: .orange, help: timer.isRunning ? "Duraklat" : "Devam") { timer.toggle() }
                        roundButton("xmark", color: .white.opacity(0.15), help: "İptal") { timer.cancel() }
                    }
                    pill("+1 dk", icon: "plus", color: .white.opacity(0.15)) { timer.addMinute() }
                }
            }
            .frame(width: 208, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func roundButton(_ icon: String, color: Color, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 28, height: 28)
                .background(Circle().fill(color))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func pill(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(Capsule().fill(color))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct StopwatchView: View {
    @ObservedObject var stopwatch: StopwatchManager

    var body: some View {
        HStack(spacing: 24) {
            VStack(spacing: 12) {
                Text(stopwatch.text)
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(stopwatch.isRunning ? Color.white : Color.white.opacity(0.75))
                HStack(spacing: 10) {
                    circleButton(stopwatch.isRunning ? "Tur" : "Sıfırla",
                                 color: .white.opacity(0.15),
                                 enabled: stopwatch.isActive) {
                        stopwatch.isRunning ? stopwatch.lap() : stopwatch.reset()
                    }
                    circleButton(stopwatch.isRunning ? "Durdur" : "Başlat",
                                 color: stopwatch.isRunning ? .red.opacity(0.75) : .green.opacity(0.75),
                                 enabled: true) { stopwatch.toggle() }
                }
            }
            .frame(width: 220)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    if stopwatch.laps.isEmpty {
                        Text("Turlar burada görünür")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .padding(.top, 30)
                    }
                    ForEach(Array(stopwatch.laps.enumerated()), id: \.offset) { i, t in
                        let n = stopwatch.laps.count - i
                        let prev = i + 1 < stopwatch.laps.count ? stopwatch.laps[i + 1] : 0
                        HStack {
                            Text("Tur \(n)").foregroundStyle(.secondary)
                            Spacer()
                            Text("+" + StopwatchManager.format(t - prev, centis: true)).foregroundStyle(.secondary)
                            Text(StopwatchManager.format(t, centis: true))
                        }
                        .font(.system(size: 11, weight: .medium))
                        .monospacedDigit()
                        Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
                    }
                }
            }
            .frame(width: 220)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func circleButton(_ title: String, color: Color, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 64, height: 30)
                .background(Capsule().fill(color))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

// MARK: - Cihaz pilleri

struct DevicesTab: View {
    @ObservedObject var devices: DevicesManager

    var body: some View {
        Group {
            if devices.items.isEmpty {
                VStack(spacing: 8) {
                    if devices.loading {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "airpods").font(.system(size: 24))
                        Text("Pil bilgisi veren bağlı cihaz yok").font(.system(size: 12))
                    }
                }
                .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 18) {
                        ForEach(devices.items) { item in
                            DeviceRing(item: item)
                        }
                    }
                    .padding(.horizontal, 4)
                    .frame(minWidth: 560)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DeviceRing: View {
    let item: DevicesManager.Item

    private var color: Color {
        if item.charging { return .green }
        if item.level <= 20 { return .red }
        return .green
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 6)
                Circle()
                    .trim(from: 0, to: CGFloat(max(1, item.level)) / 100)
                    .stroke(color, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: item.icon)
                    .font(.system(size: 20))
                if item.charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.green)
                        .offset(y: -22)
                }
            }
            .frame(width: 68, height: 68)
            Text("%\(item.level)")
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
            Text(item.name)
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(maxWidth: 86)
        }
        .help("\(item.name): %\(item.level)")
    }
}

// MARK: - Kamera aynası

struct CameraTab: View {
    @ObservedObject var camera: CameraManager

    var body: some View {
        if camera.authorized == false {
            VStack(spacing: 8) {
                Image(systemName: "video.slash.fill").font(.system(size: 26))
                Text("Kamera izni verilmemiş").font(.system(size: 12))
                Button("Ayarları aç") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .controlSize(.small)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            CameraPreview(session: camera.session)
                .frame(width: 280, height: 158)
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.1)))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
