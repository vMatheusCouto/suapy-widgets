import Foundation

/// JSON files in the app group container, shared by the app and the widgets.
enum Store {
    /// "<team id>.dev.aulas", filled in from the signing team at build time.
    private static let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String ?? ""

    static func loadSnapshot() -> Snapshot? { load("snapshot.json") }
    static func save(_ snapshot: Snapshot) throws { try write(snapshot, "snapshot.json") }
    static func deleteSnapshot() {
        if let url = url("snapshot.json") { try? FileManager.default.removeItem(at: url) }
    }

    static func loadBells() -> BellTable { load("bells.json") ?? .ifrn }
    static func save(_ bells: BellTable) throws { try write(bells, "bells.json") }

    static func loadSchedule() -> Schedule? {
        loadSnapshot().map { Schedule(snapshot: $0, bells: loadBells()) }
    }

    private static func url(_ name: String) -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appending(path: name)
    }

    private static func load<T: Decodable>(_ name: String) -> T? {
        guard let url = url(name), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private static func write(_ value: some Encodable, _ name: String) throws {
        guard let url = url(name) else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
}
