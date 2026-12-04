import Foundation
import ObjectiveC
import CoreAudio
import AudioToolbox
import CoreGraphics

/// Ses seviyesini (CoreAudio) ve ekran parlaklığını (DisplayServices) okur/ayarlar.
final class SystemLevelsManager: ObservableObject {
    @Published var volume: Float = 0
    @Published var muted = false
    @Published var brightness: Float = 0
    @Published var brightnessAvailable = false
    @Published var keyboardBrightness: Float = 0
    @Published var keyboardAvailable = false

    var onVolumeChange: (() -> Void)?
    var onBrightnessChange: (() -> Void)?

    private var device = AudioObjectID(kAudioObjectUnknown)
    private var volumeListener: AudioObjectPropertyListenerBlock?
    private var suppressVolumeUntil = Date.distantPast
    private var suppressBrightnessUntil = Date.distantPast
    private var brightnessTimer: Timer?

    private typealias GetBrightness = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightness = @convention(c) (UInt32, Float) -> Int32
    private var getB: GetBrightness?
    private var setB: SetBrightness?

    // Klavye ışığı: CoreBrightness'taki KeyboardBrightnessClient.
    private typealias KBGet = @convention(c) (AnyObject, Selector, UInt64) -> Float
    private typealias KBSet = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
    private var kbClient: NSObject?
    private var kbID: UInt64 = 0
    private var kbGet: KBGet?
    private var kbSet: KBSet?

    var volumeIcon: String {
        if muted || volume < 0.01 { return "speaker.slash.fill" }
        if volume < 0.33 { return "speaker.wave.1.fill" }
        if volume < 0.66 { return "speaker.wave.2.fill" }
        return "speaker.wave.3.fill"
    }

    init() {
        loadDisplayServices()
        loadKeyboardBrightness()

        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &addr, .main) { [weak self] _, _ in
            self?.attachDevice()
        }
        attachDevice()

        if brightnessAvailable || keyboardAvailable {
            brightnessTimer = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
                self?.readBrightness(notify: true)
                self?.readKeyboard()
            }
        }
    }

    // MARK: - Ses

    private static func volumeAddress() -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
    }

    private static func muteAddress() -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
    }

    private func defaultDevice() -> AudioObjectID {
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return id
    }

    private func attachDevice() {
        if device != kAudioObjectUnknown, let old = volumeListener {
            var a = Self.volumeAddress()
            AudioObjectRemovePropertyListenerBlock(device, &a, .main, old)
            var m = Self.muteAddress()
            AudioObjectRemovePropertyListenerBlock(device, &m, .main, old)
        }
        device = defaultDevice()
        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.readVolume(notify: true) }
        volumeListener = listener
        var a = Self.volumeAddress()
        AudioObjectAddPropertyListenerBlock(device, &a, .main, listener)
        var m = Self.muteAddress()
        AudioObjectAddPropertyListenerBlock(device, &m, .main, listener)
        readVolume(notify: false)
    }

    private func readVolume(notify: Bool) {
        var v: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var a = Self.volumeAddress()
        AudioObjectGetPropertyData(device, &a, 0, nil, &size, &v)

        var m: UInt32 = 0
        size = UInt32(MemoryLayout<UInt32>.size)
        var ma = Self.muteAddress()
        let hasMute = AudioObjectGetPropertyData(device, &ma, 0, nil, &size, &m) == noErr
        let newMuted = hasMute && m != 0

        let changed = abs(v - volume) > 0.001 || newMuted != muted
        volume = v
        muted = newMuted
        if notify && changed && Date() > suppressVolumeUntil { onVolumeChange?() }
    }

    func setVolume(_ value: Float) {
        suppressVolumeUntil = Date().addingTimeInterval(0.6)
        var v = Float32(min(1, max(0, value)))
        var a = Self.volumeAddress()
        AudioObjectSetPropertyData(device, &a, 0, nil, UInt32(MemoryLayout<Float32>.size), &v)
        volume = v
        if muted && v > 0 {
            var m: UInt32 = 0
            var ma = Self.muteAddress()
            AudioObjectSetPropertyData(device, &ma, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
            muted = false
        }
    }

    // MARK: - Parlaklık

    private var builtinDisplay: CGDirectDisplayID {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        CGGetOnlineDisplayList(8, &ids, &count)
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 } ?? CGMainDisplayID()
    }

    private func loadDisplayServices() {
        guard let h = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
        else { return }
        if let g = dlsym(h, "DisplayServicesGetBrightness") { getB = unsafeBitCast(g, to: GetBrightness.self) }
        if let s = dlsym(h, "DisplayServicesSetBrightness") { setB = unsafeBitCast(s, to: SetBrightness.self) }
        var b: Float = 0
        if let getB, getB(builtinDisplay, &b) == 0 {
            brightnessAvailable = true
            brightness = b
        }
    }

    private func readBrightness(notify: Bool) {
        guard let getB else { return }
        var b: Float = 0
        guard getB(builtinDisplay, &b) == 0 else { return }
        let delta = abs(b - brightness)
        if delta > 0.001 { brightness = b }
        // Otomatik parlaklığın küçük adımlarını yok say; tuşla değiştirme ~%6'lık adımdır.
        if notify && delta > 0.04 && Date() > suppressBrightnessUntil { onBrightnessChange?() }
    }

    func setBrightness(_ value: Float) {
        guard let setB else { return }
        suppressBrightnessUntil = Date().addingTimeInterval(0.6)
        let v = min(1, max(0, value))
        _ = setB(builtinDisplay, v)
        brightness = v
    }

    // MARK: - Klavye ışığı

    private func loadKeyboardBrightness() {
        guard dlopen("/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_NOW) != nil,
              let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else { return }
        let client = cls.init()
        let idsSel = NSSelectorFromString("copyKeyboardBacklightIDs")
        let getSel = NSSelectorFromString("brightnessForKeyboard:")
        let setSel = NSSelectorFromString("setBrightness:forKeyboard:")
        guard client.responds(to: idsSel), client.responds(to: getSel), client.responds(to: setSel),
              let ids = client.perform(idsSel)?.takeRetainedValue() as? [NSNumber],
              let first = ids.first else { return }
        kbClient = client
        kbID = first.uint64Value
        kbGet = unsafeBitCast(client.method(for: getSel), to: KBGet.self)
        kbSet = unsafeBitCast(client.method(for: setSel), to: KBSet.self)
        keyboardAvailable = true
        readKeyboard()
    }

    private func readKeyboard() {
        guard let kbClient, let kbGet else { return }
        let v = kbGet(kbClient, NSSelectorFromString("brightnessForKeyboard:"), kbID)
        if abs(v - keyboardBrightness) > 0.005 { keyboardBrightness = v }
    }

    func setKeyboardBrightness(_ value: Float) {
        guard let kbClient, let kbSet else { return }
        let v = min(1, max(0, value))
        _ = kbSet(kbClient, NSSelectorFromString("setBrightness:forKeyboard:"), v, kbID)
        keyboardBrightness = v
    }
}
