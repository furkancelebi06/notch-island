import SwiftUI

struct NotchRootView: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var settings = AppSettings.shared

    var body: some View {
        let size = vm.currentSize
        let topR: CGFloat = vm.isExpanded ? 14 : vm.closedFlare
        let botR: CGFloat = vm.isExpanded ? 28 : 10

        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                IslandBackground(shape: NotchShape(topRadius: topR, bottomRadius: botR),
                                 glass: settings.glass && vm.isExpanded,
                                 notchFraction: vm.notchSize.height / max(1, size.height))

                Group {
                    if vm.isExpanded {
                        ExpandedView(vm: vm, settings: settings)
                            .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
                    } else {
                        PeekView(vm: vm, music: vm.music, battery: vm.battery,
                                 levels: vm.levels, timer: vm.timer, stopwatch: vm.stopwatch,
                                 quit: vm.quitGuard)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, topR)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(NotchShape(topRadius: topR, bottomRadius: botR))
            .shadow(color: .black.opacity(vm.isExpanded ? 0.45 : 0), radius: 14, y: 6)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
        .foregroundStyle(.white)
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: vm.isExpanded)
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: size)
    }
}

// MARK: - Kapalı hal: çentiğin iki yanında küçük göstergeler

struct PeekView: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var music: MusicManager
    @ObservedObject var battery: BatteryManager
    @ObservedObject var levels: SystemLevelsManager
    @ObservedObject var timer: TimerManager
    @ObservedObject var stopwatch: StopwatchManager
    @ObservedObject var quit: QuitGuard

    var body: some View {
        if vm.peek == .none {
            Color.clear
        } else {
            HStack(spacing: 0) {
                left
                    .frame(width: vm.peekSide, alignment: .leading)
                    .padding(.leading, 10)
                    .frame(width: vm.peekSide, alignment: .leading)
                Color.clear.frame(width: vm.notchSize.width)
                right
                    .padding(.trailing, 10)
                    .frame(width: vm.peekSide, alignment: .trailing)
            }
            .frame(height: vm.notchSize.height)
            .font(.system(size: 12, weight: .semibold))
        }
    }

    @ViewBuilder private var left: some View {
        switch vm.peek {
        case .music:
            Group {
                if let art = music.artwork {
                    Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 11))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.white.opacity(0.15))
                }
            }
            .frame(width: 22, height: 22)
            .clipShape(RoundedRectangle(cornerRadius: 6))
        case .charging:
            Image(systemName: battery.isPluggedIn ? "bolt.fill" : "powerplug.fill")
                .foregroundStyle(battery.isPluggedIn ? Color.green : Color.gray)
        case .volume:
            Image(systemName: levels.volumeIcon)
        case .brightness:
            Image(systemName: "sun.max.fill")
        case .keyboard:
            Image(systemName: "light.max")
        case .stopwatch:
            Image(systemName: "stopwatch").foregroundStyle(.orange)
        case .quitHold:
            if let icon = quit.targetApp?.icon {
                Image(nsImage: icon).resizable().frame(width: 20, height: 20)
            } else {
                Image(systemName: "power")
            }
        case .timerRunning, .timerDone:
            Image(systemName: "timer").foregroundStyle(.orange)
        case .colorPicked:
            Circle()
                .fill(Color(nsColor: vm.pickedColor))
                .overlay(Circle().stroke(Color.white.opacity(0.4), lineWidth: 1))
                .frame(width: 16, height: 16)
        case .none:
            EmptyView()
        }
    }

    @ViewBuilder private var right: some View {
        switch vm.peek {
        case .music:
            EqualizerBars(playing: music.isPlaying)
        case .charging:
            HStack(spacing: 5) {
                Text("%\(battery.level)")
                    .foregroundStyle(battery.isPluggedIn ? Color.green : Color.white)
                BatteryIcon(level: battery.level, charging: battery.isPluggedIn)
            }
        case .volume:
            LevelBar(value: levels.muted ? 0 : levels.volume)
        case .brightness:
            LevelBar(value: levels.brightness)
        case .keyboard:
            LevelBar(value: levels.keyboardBrightness)
        case .stopwatch:
            Text(stopwatch.shortText).monospacedDigit().foregroundStyle(.orange)
        case .quitHold:
            LevelBar(value: Float(quit.progress ?? 0), tint: .red)
                .help("Çıkmak için ⌘Q'ya basılı tut")
        case .timerRunning:
            Text(timer.text).monospacedDigit().foregroundStyle(.orange)
        case .timerDone:
            Text("Bitti!").foregroundStyle(.orange)
        case .colorPicked:
            Text(vm.pickedHex)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .fixedSize()
                .help("Panoya kopyalandı")
        case .none:
            EmptyView()
        }
    }
}

/// Adanın arka planı: kapalıyken düz siyah (donanım çentiğiyle birleşsin diye),
/// açıkken isteğe bağlı Liquid Glass. Üst kısım her zaman siyaha karışır.
struct IslandBackground<S: Shape>: View {
    let shape: S
    let glass: Bool
    let notchFraction: CGFloat

    var body: some View {
        ZStack {
            glassLayer
            shape.fill(Color.black).opacity(glass ? 0 : 1)
            if glass {
                shape.fill(LinearGradient(
                    stops: [.init(color: .black, location: 0),
                            .init(color: .black, location: notchFraction * 0.6),
                            .init(color: .black.opacity(0), location: min(1, notchFraction * 1.6))],
                    startPoint: .top, endPoint: .bottom))
            }
        }
        .animation(.easeInOut(duration: 0.25), value: glass)
    }

    @ViewBuilder private var glassLayer: some View {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), glass {
            Color.clear.glassEffect(.regular.tint(Color.black.opacity(0.35)), in: shape)
        } else {
            shape.fill(Color.black.opacity(glass ? 0.85 : 0))
        }
        #else
        shape.fill(Color.black.opacity(glass ? 0.85 : 0))
        #endif
    }
}
