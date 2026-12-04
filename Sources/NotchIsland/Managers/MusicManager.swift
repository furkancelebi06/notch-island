import AppKit

/// Çalan şarkıyı okur ve kontrol eder.
///
/// Asıl kaynak sistemin "Şu An Çalan" bilgisidir (YouTube Music, Safari, Chrome, VLC, Spotify, Müzik…).
/// macOS bu bilgiyi yalnızca Apple imzalı süreçlere verdiği için uygulamanın içindeki
/// NowPlaying.dylib yardımcısı /usr/bin/perl içinde çalıştırılır. Yardımcı başlatılamazsa
/// Spotify ve Apple Music için AppleScript yedeği kullanılır.
final class MusicManager: ObservableObject {
    @Published var title = ""
    @Published var artist = ""
    @Published var album = ""
    @Published var isPlaying = false
    @Published var position: Double = 0
    @Published var duration: Double = 0
    @Published var artwork: NSImage?
    /// Çalan uygulama (ör. Spotify, Google Chrome).
    @Published var appName = ""
    @Published var appBundleID: String?
    /// AppleScript yedeği kullanılırken macOS izin vermediyse true olur.
    @Published var permissionDenied = false

    var hasTrack: Bool { !title.isEmpty }

    private var helper: Process?
    private var helperInput: FileHandle?
    private var helperFailures = 0
    private var lineBuffer = Data()
    private var lastHelperData = Date.distantPast
    private var lastPID: Int32 = 0

    private let fallback = AppleScriptMusic()
    private var fallbackTimer: Timer?

    init() {
        if !startHelper() { startFallback() }
    }

    deinit { helper?.terminate() }

    // MARK: - Kontroller

    func playPause() {
        isPlaying.toggle()
        if helper != nil { sendHelper("toggle") } else { fallback.send("playpause", then: pollFallback) }
    }

    func next() {
        if helper != nil { sendHelper("next") } else { fallback.send("next track", then: pollFallback) }
    }

    func previous() {
        if helper != nil { sendHelper("prev") } else { fallback.send("previous track", then: pollFallback) }
    }

    func openSourceApp() {
        if let id = appBundleID { Self.openApp(id) }
    }

    static func openApp(_ bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    // MARK: - Yardımcı süreç

    private func startHelper() -> Bool {
        guard let lib = Bundle.main.url(forResource: "NowPlaying", withExtension: "dylib"),
              FileManager.default.fileExists(atPath: "/usr/bin/perl") else { return false }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = ["-e", """
            use DynaLoader;
            my $l = DynaLoader::dl_load_file($ARGV[0], 0) or die DynaLoader::dl_error();
            my $s = DynaLoader::dl_find_symbol($l, "NowPlayingRun") or die "symbol";
            DynaLoader::dl_install_xsub("main::run", $s);
            run();
            """, lib.path]
        let out = Pipe(), inp = Pipe()
        p.standardOutput = out
        p.standardInput = inp
        p.standardError = FileHandle.nullDevice
        out.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard !data.isEmpty else { return }
            DispatchQueue.main.async { self?.consume(data) }
        }
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.helperDied() }
        }
        do { try p.run() } catch { return false }
        helper = p
        helperInput = inp.fileHandleForWriting
        return true
    }

    private func helperDied() {
        helper = nil
        helperInput = nil
        helperFailures += 1
        // Birkaç kez yeniden dene; olmuyorsa AppleScript yedeğine geç.
        if helperFailures < 3, startHelper() { return }
        startFallback()
    }

    private func sendHelper(_ cmd: String) {
        try? helperInput?.write(contentsOf: Data((cmd + "\n").utf8))
    }

    private func consume(_ data: Data) {
        lineBuffer.append(data)
        while let nl = lineBuffer.firstIndex(of: 0x0A) {
            let line = lineBuffer[lineBuffer.startIndex..<nl]
            lineBuffer.removeSubrange(lineBuffer.startIndex...nl)
            if let obj = try? JSONSerialization.jsonObject(with: line) as? [String: Any] {
                helperFailures = 0
                lastHelperData = Date()
                apply(helperInfo: obj)
            }
        }
    }

    private func apply(helperInfo d: [String: Any]) {
        let t = d["Title"] as? String ?? ""
        let pid = (d["pid"] as? NSNumber)?.int32Value ?? 0
        guard !t.isEmpty, pid > 0 else { clear(); return }

        let playing = (d["playing"] as? Bool) ?? false
        if title != t { title = t; artwork = nil }
        let a = d["Artist"] as? String ?? ""
        if artist != a { artist = a }
        let al = d["Album"] as? String ?? ""
        if album != al { album = al }
        if isPlaying != playing { isPlaying = playing }
        duration = (d["Duration"] as? NSNumber)?.doubleValue ?? 0

        var pos = (d["ElapsedTime"] as? NSNumber)?.doubleValue ?? 0
        if playing, let ts = (d["Timestamp"] as? NSNumber)?.doubleValue {
            let rate = (d["PlaybackRate"] as? NSNumber)?.doubleValue ?? 1
            pos += (Date().timeIntervalSince1970 - ts) * (rate > 0 ? rate : 1)
        }
        position = duration > 0 ? min(duration, max(0, pos)) : max(0, pos)

        if pid != lastPID {
            lastPID = pid
            let app = NSRunningApplication(processIdentifier: pid)
            appBundleID = app?.bundleIdentifier
            appName = app?.localizedName ?? ""
        }
        if let b64 = d["Artwork"] as? String, let data = Data(base64Encoded: b64) {
            artwork = NSImage(data: data)
        }
    }

    private func clear() {
        guard !title.isEmpty || artwork != nil else { return }
        title = ""; artist = ""; album = ""
        isPlaying = false; artwork = nil
        position = 0; duration = 0
        appName = ""; appBundleID = nil; lastPID = 0
    }

    // MARK: - AppleScript yedeği (yalnızca Spotify ve Apple Music)

    private func startFallback() {
        guard fallbackTimer == nil else { return }
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.pollFallback() }
        pollFallback()
    }

    private func pollFallback() {
        fallback.poll { [weak self] info, denied, art in
            guard let self else { return }
            if self.permissionDenied != denied { self.permissionDenied = denied }
            guard let info else { self.clear(); return }
            if self.title != info.title { self.title = info.title; self.artwork = nil }
            if self.artist != info.artist { self.artist = info.artist }
            if self.album != info.album { self.album = info.album }
            if self.isPlaying != info.playing { self.isPlaying = info.playing }
            self.position = info.position
            self.duration = info.duration
            self.appBundleID = info.bundleID
            self.appName = info.appName
            if let art { self.artwork = art }
        }
    }
}

/// Eski yöntem: Spotify ve Müzik uygulamalarını AppleScript ile sorgular.
private final class AppleScriptMusic {
    struct Info {
        var appName: String
        var bundleID: String
        var playing: Bool
        var title: String
        var artist: String
        var album: String
        var position: Double
        var duration: Double
        var artURL: String
    }

    private let queue = DispatchQueue(label: "notch.music.applescript")
    private var scripts: [String: NSAppleScript] = [:]
    private var busy = false
    private var current: (name: String, id: String)?
    private var artKey = ""

    private static let apps = [("Spotify", "com.spotify.client"), ("Music", "com.apple.Music")]

    func send(_ command: String, then done: @escaping () -> Void) {
        guard let app = current else { return }
        queue.async { [weak self] in
            _ = self?.run("tell application \"\(app.name)\" to \(command)").0
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: done)
        }
    }

    /// Sonucu ana iş parçacığında döndürür: bilgi, izin reddi, yeni kapak (varsa).
    func poll(_ done: @escaping (Info?, Bool, NSImage?) -> Void) {
        guard !busy else { return }
        let running = Self.apps.filter { !NSRunningApplication.runningApplications(withBundleIdentifier: $0.1).isEmpty }
        guard !running.isEmpty else { done(nil, false, nil); return }
        busy = true
        let preferred = current?.id
        queue.async { [weak self] in
            guard let self else { return }
            var found: [Info] = []
            var denied = false
            for (name, id) in running {
                let (i, d) = self.fetch(name: name, id: id)
                denied = denied || d
                if let i { found.append(i) }
            }
            let best = found.first(where: \.playing) ?? found.first(where: { $0.bundleID == preferred }) ?? found.first
            var art: NSImage?
            if let best {
                let key = "\(best.bundleID)|\(best.title)|\(best.album)"
                if key != self.artKey {
                    self.artKey = key
                    art = self.loadArtwork(best)
                }
            }
            DispatchQueue.main.async {
                self.busy = false
                self.current = best.map { ($0.appName == "Spotify" ? "Spotify" : "Music", $0.bundleID) }
                done(best, denied, art)
            }
        }
    }

    private func fetch(name: String, id: String) -> (Info?, Bool) {
        let spotify = name == "Spotify"
        let script = """
        tell application "\(name)"
            if player state is stopped then return {"stopped", "", "", "", 0, 0, ""}
            set t to current track
            if player state is playing then
                set s to "playing"
            else
                set s to "paused"
            end if
            return {s, name of t, artist of t, album of t, player position, \(spotify ? "(duration of t) / 1000" : "duration of t"), \(spotify ? "artwork url of t" : "\"\"")}
        end tell
        """
        let (res, denied) = run(script)
        guard let d = res, d.numberOfItems >= 7, d.atIndex(1)?.stringValue != "stopped" else { return (nil, denied) }
        return (Info(appName: spotify ? "Spotify" : "Müzik", bundleID: id,
                     playing: d.atIndex(1)?.stringValue == "playing",
                     title: d.atIndex(2)?.stringValue ?? "",
                     artist: d.atIndex(3)?.stringValue ?? "",
                     album: d.atIndex(4)?.stringValue ?? "",
                     position: d.atIndex(5)?.doubleValue ?? 0,
                     duration: d.atIndex(6)?.doubleValue ?? 0,
                     artURL: d.atIndex(7)?.stringValue ?? ""), denied)
    }

    private func loadArtwork(_ info: Info) -> NSImage? {
        if info.bundleID == "com.spotify.client" {
            guard let url = URL(string: info.artURL), let data = try? Data(contentsOf: url) else { return nil }
            return NSImage(data: data)
        }
        let script = """
        tell application "Music"
            if (count of artworks of current track) > 0 then return data of artwork 1 of current track
        end tell
        """
        guard let d = run(script).0 else { return nil }
        return NSImage(data: d.data)
    }

    private func run(_ source: String) -> (NSAppleEventDescriptor?, Bool) {
        let script: NSAppleScript
        if let cached = scripts[source] {
            script = cached
        } else {
            guard let s = NSAppleScript(source: source) else { return (nil, false) }
            var e: NSDictionary?
            s.compileAndReturnError(&e)
            if e != nil { return (nil, false) }
            scripts[source] = s
            script = s
        }
        var err: NSDictionary?
        let result = script.executeAndReturnError(&err)
        let denied = (err?[NSAppleScript.errorNumber] as? Int) == -1743
        return (err == nil ? result : nil, denied)
    }
}
