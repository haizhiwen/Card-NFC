import Foundation

struct AccessCard: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var name: String = ""
    var cardNumber: String = ""
    var uid: String = ""
    var location: String = ""
    var note: String = ""
    var createdAt: Date = Date()
}

@MainActor
final class CardStore: ObservableObject {
    @Published var cards: [AccessCard] = []

    private let fileURL: URL = {
        let fm = FileManager.default
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let folder = dir.appendingPathComponent("AccessCardNFC", isDirectory: true)
        if !fm.fileExists(atPath: folder.path) {
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        return folder.appendingPathComponent("cards.json")
    }()

    init() {
        load()
    }

    func add(_ card: AccessCard) {
        cards.append(card)
        save()
    }

    func update(_ card: AccessCard) {
        guard let index = cards.firstIndex(where: { $0.id == card.id }) else { return }
        cards[index] = card
        save()
    }

    func delete(_ card: AccessCard) {
        cards.removeAll { $0.id == card.id }
        save()
    }

    func delete(at offsets: IndexSet) {
        cards.remove(atOffsets: offsets)
        save()
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        cards = (try? JSONDecoder().decode([AccessCard].self, from: data)) ?? []
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(cards) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
