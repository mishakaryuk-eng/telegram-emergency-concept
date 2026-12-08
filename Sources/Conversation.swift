import SwiftUI
import MapKit

enum Person: String, Codable, CaseIterable, Identifiable {
    case michael, sasha, ilya, lena, anna, maya, noah, theo
    var id: Self { self }
    var name: String { rawValue.capitalized }
    var presence: String {
        switch self {
        case .sasha, .maya: "online"
        case .ilya: "last seen 5 minutes ago"
        case .anna: "last seen 12 minutes ago"
        case .noah: "last seen yesterday"
        default: "last seen recently"
        }
    }
}

extension Color {
    init(rgb: Int) {
        self.init(red: Double(rgb >> 16 & 255) / 255,
                  green: Double(rgb >> 8 & 255) / 255,
                  blue: Double(rgb & 255) / 255)
    }
    static let telegramBlue = Color(rgb: 0x0088ff)
    static let telegramRedHex = 0xff3b30
    static let telegramRed = Color(rgb: telegramRedHex)
    static let telegramPanel = Color(rgb: 0xf7f7f7)
    static let telegramGrey = Color(rgb: 0x8e8e93)
}

struct SharedPoint: Codable, Equatable {
    var latitude: Double
    var longitude: Double
    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
    static let demo = Self(latitude: 40.7412, longitude: -73.9880)
    static let demoName = "Madison Square Park, New York"
}

struct Message: Codable, Identifiable {
    let id: UUID
    let sender: Person
    let recipient: Person
    let text: String
    let time: String
    let point: SharedPoint?
    let yesterday: Bool
    static let emergency = "I’m in an emergency. Here’s my location."

    init(_ text: String, from sender: Person, to recipient: Person, at time: String,
         point: SharedPoint? = nil, yesterday: Bool = false) {
        self.id = UUID()
        self.text = text
        self.sender = sender
        self.recipient = recipient
        self.time = time
        self.point = point
        self.yesterday = yesterday
    }
}

@MainActor final class Conversation: ObservableObject {
    @Published private(set) var person: Person
    @Published var peer: Person?
    @Published private(set) var messages: [Message]
    @Published private(set) var unread: Set<UUID>
    @Published private(set) var pending: Bool
    @Published private(set) var activeRecipients: Set<Person>
    var showingAlert: Bool { person == .michael && pending }
    var emergencyMode: Bool { person == .michael && !activeRecipients.isEmpty }

    private struct Saved: Codable {
        var messages: [Message]
        var unread: Set<UUID>
        var pending: Bool
        var active: Set<Person>
    }
    private let defaults: UserDefaults
    private let key = "emergency-mode-local-demo-v2"
    private static let seeds = [
        Message("How was your walk?", from: .lena, to: .michael, at: "12:20 PM"),
        Message("I can pick you up if you need a ride.", from: .ilya, to: .michael, at: "1:50 PM"),
        Message("Are we still on for tomorrow?", from: .ilya, to: .sasha, at: "1:50 PM"),
        Message("How was your walk?", from: .lena, to: .sasha, at: "12:20 PM"),
        Message("I’m heading out now.", from: .michael, to: .sasha, at: "1:48 PM"),
        Message("I’ll be home for a while.", from: .sasha, to: .michael, at: "1:50 PM"),
        Message("Let me know when you get there.", from: .sasha, to: .michael, at: "2:11 PM")
    ]

    init(defaults: UserDefaults = .standard, arguments: [String] = ProcessInfo.processInfo.arguments) {
        self.defaults = defaults
        let account = arguments.first { $0.hasPrefix("--account=") }
        person = account.flatMap { Person(rawValue: String($0.dropFirst(10))) } ?? .michael
        let existing = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Saved.self, from: $0) }
        if let existing, !arguments.contains("--fresh-demo") {
            messages = existing.messages
            unread = existing.unread
            pending = existing.pending
            activeRecipients = existing.active
        } else {
            messages = Self.seeds
            unread = Set(Self.seeds.filter { $0.sender == .lena }.map(\.id))
            pending = !arguments.contains("--waiting-for-event")
            activeRecipients = []
        }
        save()
    }

    var contacts: [Person] { Person.allCases.filter { $0 != person } }
    var allChatsByRecency: [Person] {
        contacts.sorted { lastIndex(with: $0) > lastIndex(with: $1) }
    }
    var inbox: [Person] {
        emergencyMode ? allChatsByRecency.filter(activeRecipients.contains) : allChatsByRecency
    }
    func dialogue(with p: Person) -> [Message] {
        messages.filter { ($0.recipient == person && $0.sender == p) || ($0.sender == person && $0.recipient == p) }
    }
    func unreadCount(outside chat: Person) -> Int {
        messages.lazy.filter { message in
            message.recipient == self.person && message.sender != chat && self.unread.contains(message.id)
                && (!self.emergencyMode || self.activeRecipients.contains(message.sender))
        }.count
    }
    private func lastIndex(with p: Person) -> Int {
        messages.lastIndex { ($0.recipient == person && $0.sender == p) || ($0.sender == person && $0.recipient == p) } ?? -1
    }
    func open(_ contact: Person) {
        guard !showingAlert, contacts.contains(contact), !emergencyMode || activeRecipients.contains(contact) else { return }
        guard peer != contact else { return }
        var remainingUnread = unread
        for message in dialogue(with: contact) where message.recipient == person {
            remainingUnread.remove(message.id)
        }
        let changed = remainingUnread != unread
        if changed { unread = remainingUnread }
        peer = contact
        if changed { save() }
    }
    func changeAccount(_ account: Person) { person = account; peer = nil }
    func beginDemoAlert() {
        guard person == .michael, !pending, activeRecipients.isEmpty else { return }
        peer = nil
        pending = true
        save()
    }
    func cancelAlert() {
        guard showingAlert else { return }
        pending = false
        save()
    }
    func endMode() {
        guard emergencyMode else { return }
        activeRecipients = []
        save()
    }
    func sendAlert(to selection: Set<Person>) {
        let recipients = selection.intersection(contacts)
        guard showingAlert, !recipients.isEmpty else { return }
        pending = false
        activeRecipients = recipients
        send(Message.emergency, point: .demo, to: recipients)
    }
    func send(_ text: String, point: SharedPoint? = nil, to people: Set<Person>) {
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US")
        clock.dateFormat = "h:mm a"
        let time = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--demo-message-time=") })
            .map { String($0.dropFirst("--demo-message-time=".count)) } ?? clock.string(from: Date())
        for p in contacts where people.contains(p) {
            let m = Message(text, from: person, to: p, at: time, point: point)
            messages.append(m)
            unread.insert(m.id)
        }
        save()
    }
    private func save() {
        let state = Saved(messages: messages, unread: unread, pending: pending, active: activeRecipients)
        if let data = try? JSONEncoder().encode(state) { defaults.set(data, forKey: key) }
    }
}
