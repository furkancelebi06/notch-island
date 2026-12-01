import AppKit

/// Spotify ve Apple Music'ten çalan şarkıyı AppleScript ile okur ve kontrol eder.
final class MusicManager: ObservableObject {
    enum Source: String { case spotify = "Spotify", music = "Music" }

    @Published var title = ""
    @Published var artist = ""
    @Published var album = ""
    @Published var isPlaying = false
    @Published var position: Double = 0
    @Published var duration: Double = 0
    @Published var artwork: NSImage?
    @Published var source: Source?
    /// macOS, Spotify/Müzik ile konuşma iznini vermediyse true olur.
    @Published var permissionDenied = false

    var hasTrack: Bool { source != nil && !title.isEmpty }

    private struct Info {
        var source: Source
        var playing: Bool
        var title: String
        var artist: String
        var album: String
        var position: Double
        var duration: Double
        var artURL: String
    }

    private let queue = DispatchQueue(label: "notch.music")
    private var timer: Timer?
    private var artKey = ""
    private var busy = false
    private var scripts: [String: NSAppleScript] = [:]  // yalnızca queue üzerinde kullanılır

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in self?.poll() }
        poll()
    }

    // MARK: - Kontroller

    func playPause() { send("playpause"); isPlaying.toggle() }
    func next() { send("next track") }
    func previous() { send("previous track") }

    static func openApp(_ bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }

    private func send(_ command: String) {
        guard let src = source else { return }
        queue.async { [weak self] in
            _ = self?.run("tell application \"\(src.rawValue)\" to \(command)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.poll() }
        }
    }

    // MARK: - Okuma

    private func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    private func poll() {
        guard !busy else { return }
        let spotifyOn = isRunning("com.spotify.client")
        let musicOn = isRunning("com.apple.Music")
        guard spotifyOn || musicOn else { apply(nil); return }

        busy = true
        let preferred = source
        queue.async { [weak self] in
            guard let self else { return }
            var found: [Info] = []
            if spotifyOn, let i = self.fetch(.spotify) { found.append(i) }
            if musicOn, let i = self.fetch(.music) { found.append(i) }
            let best = found.first(where: { $0.playing })
                ?? found.first(where: { $0.source == preferred })
                ?? found.first
            DispatchQueue.main.async {
                self.busy = false
                self.apply(best)
            }
        }
    }

    private func fetch(_ src: Source) -> Info? {
        let durationExpr = src == .spotify ? "(duration of t) / 1000" : "duration of t"
        let artExpr = src == .spotify ? "artwork url of t" : "\"\""
        let script = """
        tell application "\(src.rawValue)"
            if player state is stopped then return {"stopped", "", "", "", 0, 0, ""}
            set t to current track
            if player state is playing then
                set s to "playing"
            else
                set s to "paused"
            end if
            return {s, name of t, artist of t, album of t, player position, \(durationExpr), \(artExpr)}
        end tell
        """
        guard let d = run(script), d.numberOfItems >= 7 else { return nil }
        let state = d.atIndex(1)?.stringValue ?? "stopped"
        if state == "stopped" { return nil }
        return Info(
            source: src,
            playing: state == "playing",
            title: d.atIndex(2)?.stringValue ?? "",
            artist: d.atIndex(3)?.stringValue ?? "",
            album: d.atIndex(4)?.stringValue ?? "",
            position: d.atIndex(5)?.doubleValue ?? 0,
            duration: d.atIndex(6)?.doubleValue ?? 0,
            artURL: d.atIndex(7)?.stringValue ?? ""
        )
    }

    /// Derlenmiş betikleri önbellekte tutar. Yalnızca `queue` üzerinden çağrılmalı.
    private func run(_ source: String) -> NSAppleEventDescriptor? {
        let script: NSAppleScript
        if let cached = scripts[source] {
            script = cached
        } else {
            guard let s = NSAppleScript(source: source) else { return nil }
            var compileErr: NSDictionary?
            s.compileAndReturnError(&compileErr)
            if compileErr != nil { return nil }
            scripts[source] = s
            script = s
        }
        var err: NSDictionary?
        let result = script.executeAndReturnError(&err)
        let denied = (err?[NSAppleScript.errorNumber] as? Int) == -1743
        DispatchQueue.main.async { [weak self] in
            if self?.permissionDenied != denied { self?.permissionDenied = denied }
        }
        return err == nil ? result : nil
    }

    private func apply(_ info: Info?) {
        guard let info else {
            if source != nil {
                source = nil; title = ""; artist = ""; album = ""
                isPlaying = false; artwork = nil; artKey = ""
                position = 0; duration = 0
            }
            return
        }
        if source != info.source { source = info.source }
        if title != info.title { title = info.title }
        if artist != info.artist { artist = info.artist }
        if album != info.album { album = info.album }
        if isPlaying != info.playing { isPlaying = info.playing }
        position = info.position
        duration = info.duration

        let key = "\(info.source.rawValue)|\(info.title)|\(info.album)"
        if key != artKey {
            artKey = key
            artwork = nil
            loadArtwork(info, key: key)
        }
    }

    private func loadArtwork(_ info: Info, key: String) {
        if info.source == .spotify {
            guard let url = URL(string: info.artURL), !info.artURL.isEmpty else { return }
            URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                guard let data, let img = NSImage(data: data) else { return }
                DispatchQueue.main.async { if self?.artKey == key { self?.artwork = img } }
            }.resume()
        } else {
            queue.async { [weak self] in
                let script = """
                tell application "Music"
                    if (count of artworks of current track) > 0 then return data of artwork 1 of current track
                end tell
                """
                guard let d = self?.run(script), let img = NSImage(data: d.data) else { return }
                DispatchQueue.main.async { if self?.artKey == key { self?.artwork = img } }
            }
        }
    }
}
