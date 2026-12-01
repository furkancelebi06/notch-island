import AppKit
import EventKit

/// Takvimden yaklaşan etkinlikleri okur.
final class CalendarManager: ObservableObject {
    struct Item: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let allDay: Bool
        let color: NSColor
    }

    @Published var items: [Item] = []
    @Published var status: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)

    private let store = EKEventStore()
    private var refresh: Timer?

    var hasAccess: Bool { status == .fullAccess }

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.reload()
        }
        refresh = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.reload() }
        reload()
    }

    func requestAccess() {
        store.requestFullAccessToEvents { [weak self] _, _ in
            DispatchQueue.main.async { self?.reload() }
        }
    }

    func reload() {
        status = EKEventStore.authorizationStatus(for: .event)
        guard hasAccess else { items = []; return }
        let now = Date()
        guard let end = Calendar.current.date(byAdding: .day, value: 7, to: now) else { return }
        let events = store.events(matching: store.predicateForEvents(withStart: now, end: end, calendars: nil))
        items = events
            .filter { $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(3)
            .map {
                Item(id: "\($0.eventIdentifier ?? UUID().uuidString)-\($0.startDate.timeIntervalSince1970)",
                     title: $0.title ?? "Etkinlik",
                     start: $0.startDate,
                     end: $0.endDate,
                     allDay: $0.isAllDay,
                     color: $0.calendar?.color ?? .systemBlue)
            }
    }

    static func timeText(for item: Item) -> String {
        let cal = Calendar.current
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "HH:mm"
        let time = item.allDay ? "Tüm gün" : f.string(from: item.start)
        if item.start <= Date() && !item.allDay { return "Şimdi" }
        if cal.isDateInToday(item.start) { return "Bugün \(time)" }
        if cal.isDateInTomorrow(item.start) { return "Yarın \(time)" }
        f.dateFormat = "EEE"
        return "\(f.string(from: item.start)) \(time)"
    }
}
