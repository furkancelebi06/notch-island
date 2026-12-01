import SwiftUI

struct ExpandedView: View {
    @ObservedObject var vm: NotchViewModel

    var body: some View {
        VStack(spacing: 6) {
            header
            Group {
                switch vm.tab {
                case .home: HomeTab(music: vm.music, calendar: vm.calendar, levels: vm.levels)
                case .shelf: ShelfTab(shelf: vm.shelf)
                case .timer: TimerTab(timer: vm.timer)
                case .camera: CameraTab(camera: vm.camera)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
        }
        .overlay {
            if vm.isDropTargeted {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(Color.white.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                    .padding(8)
                    .padding(.top, vm.notchSize.height)
            }
        }
    }

    /// Çentiğin iki yanında: solda sekmeler, sağda pil.
    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) {
                ForEach(NotchTab.allCases) { t in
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
            BatteryBadge(battery: vm.battery)
        }
        .frame(height: vm.notchSize.height)
        .padding(.horizontal, 14)
    }
}

struct BatteryBadge: View {
    @ObservedObject var battery: BatteryManager

    var body: some View {
        if battery.hasBattery {
            HStack(spacing: 6) {
                Text("%\(battery.level)")
                    .font(.system(size: 11, weight: .semibold))
                    .monospacedDigit()
                BatteryIcon(level: battery.level, charging: battery.isPluggedIn)
            }
        }
    }
}
