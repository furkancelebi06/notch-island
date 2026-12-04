import SwiftUI

struct ExpandedView: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var settings: AppSettings

    var body: some View {
        VStack(spacing: 6) {
            header
            Group {
                if vm.visibleTabs.isEmpty {
                    emptyState
                } else {
                    switch vm.tab {
                    case .home:
                        HomeTab(music: vm.music, calendar: vm.calendar, levels: vm.levels,
                                displays: vm.externalDisplays, settings: settings)
                    case .system: SystemTab(stats: vm.stats)
                    case .timer: TimerTab(timer: vm.timer, stopwatch: vm.stopwatch)
                    case .devices: DevicesTab(devices: vm.devices)
                    case .camera: CameraTab(camera: vm.camera)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
        }
    }

    /// Çentiğin iki yanında: solda sekmeler, sağda ayarlar.
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(vm.visibleTabs) { t in
                    Button {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) { vm.tab = t }
                    } label: {
                        Image(systemName: t.icon)
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 28, height: 22)
                            .background(Capsule().fill(Color.white.opacity(vm.tab == t ? 0.2 : 0)))
                            .foregroundStyle(vm.tab == t ? Color.white : Color.gray)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(t.title)
                }
            }
            Spacer(minLength: vm.notchSize.width + 12)
            Button {
                SettingsWindowController.shared.show()
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.gray)
                    .frame(width: 28, height: 22)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help("Ayarlar")
        }
        .frame(height: vm.notchSize.height)
        .padding(.horizontal, 14)
    }

    private var emptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "eye.slash").font(.system(size: 22))
            Text("Tüm bölümler gizli").font(.system(size: 12, weight: .medium))
            Button("Ayarları aç") { SettingsWindowController.shared.show() }
                .controlSize(.small)
        }
        .foregroundStyle(.secondary)
    }
}
