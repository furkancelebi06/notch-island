import SwiftUI
import AppKit

// MARK: - Ana sayfa: müzik + takvim + ses/parlaklık

struct HomeTab: View {
    @ObservedObject var music: MusicManager
    @ObservedObject var calendar: CalendarManager
    @ObservedObject var levels: SystemLevelsManager

    var body: some View {
        HStack(spacing: 18) {
            MusicCard(music: music)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)

            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1)

            VStack(alignment: .leading, spacing: 10) {
                CalendarCard(calendar: calendar)
                Spacer(minLength: 0)
                LevelSliders(levels: levels)
            }
            .frame(width: 190)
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
        .onTapGesture {
            MusicManager.openApp(music.source == .spotify ? "com.spotify.client" : "com.apple.Music")
        }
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
                ForEach(calendar.items.prefix(2)) { item in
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

    var body: some View {
        VStack(spacing: 6) {
            if levels.brightnessAvailable {
                row(icon: "sun.max.fill", value: Binding(
                    get: { Double(levels.brightness) },
                    set: { levels.setBrightness(Float($0)) }))
            }
            row(icon: levels.volumeIcon, value: Binding(
                get: { Double(levels.muted ? 0 : levels.volume) },
                set: { levels.setVolume(Float($0)) }))
        }
    }

    private func row(icon: String, value: Binding<Double>) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 18)
            CapsuleSlider(value: value)
        }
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

// MARK: - Zamanlayıcı

struct TimerTab: View {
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
            .frame(width: 124, height: 124)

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
