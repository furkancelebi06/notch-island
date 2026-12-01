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

// MARK: - Dosya rafı

struct ShelfTab: View {
    @ObservedObject var shelf: ShelfManager

    var body: some View {
        if shelf.items.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.system(size: 28))
                Text("Dosyaları buraya sürükle")
                    .font(.system(size: 13, weight: .medium))
                Text("Sonra raftan istediğin yere sürükleyip bırakabilirsin")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(Color.white.opacity(0.2), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
            )
        } else {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("\(shelf.items.count) dosya")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Temizle") { withAnimation { shelf.clear() } }
                        .buttonStyle(.plain)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(shelf.items, id: \.self) { url in
                            ShelfItemView(url: url) { withAnimation { shelf.remove(url) } }
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
    }
}

struct ShelfItemView: View {
    let url: URL
    let onRemove: () -> Void
    @State private var hover = false

    var body: some View {
        VStack(spacing: 4) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .frame(width: 48, height: 48)
            Text(url.lastPathComponent)
                .font(.system(size: 10))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 76)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(hover ? 0.12 : 0.05)))
        .overlay(alignment: .topTrailing) {
            if hover {
                Button(action: onRemove) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white, Color.gray)
                }
                .buttonStyle(.plain)
                .offset(x: 4, y: -4)
            }
        }
        .onHover { hover = $0 }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        .onTapGesture(count: 2) { NSWorkspace.shared.open(url) }
        .contextMenu {
            Button("Aç") { NSWorkspace.shared.open(url) }
            Button("Finder'da göster") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Divider()
            Button("Raftan kaldır", action: onRemove)
        }
        .help(url.path)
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
