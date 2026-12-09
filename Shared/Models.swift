import Foundation

/// Everything the widgets need, written by the app and read by the extension.
struct Snapshot: Codable, Sendable, Equatable {
    var period: String
    var updatedAt: Date
    var termStart: Date?
    var termEnd: Date?
    var courses: [Course]
    var grades: [Grade]
    var assessments: [Assessment]
    /// nil when SUAP's class records could not be read.
    var history: [DayRecord]?
}

struct Course: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var name: String
    var rooms: [String]
    /// Raw SUAP code, e.g. "2V34 / 4V56".
    var scheduleCode: String

    var room: String? { rooms.isEmpty ? nil : rooms.joined(separator: ", ") }
}

struct Grade: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var name: String
    var absences: Int?
    /// 0–100, as reported by SUAP.
    var attendance: Double?
    var average: String?
    var status: String?
}

struct Assessment: Codable, Sendable, Equatable, Identifiable {
    var id: String
    var title: String
    var course: String
    var date: Date
}

/// Clock times for SUAP's numbered class slots, keyed by shift: M, V or N.
struct BellTable: Codable, Sendable, Equatable {
    struct Slot: Codable, Sendable, Equatable {
        var start: Int  // minutes after midnight
        var end: Int
    }

    var shifts: [String: [Slot]]

    func slot(_ shift: String, _ number: Int) -> Slot? {
        guard let slots = shifts[shift], slots.indices.contains(number - 1) else { return nil }
        return slots[number - 1]
    }

    /// V3–V6 and N1–N2 match IFRN's published manual (São Gonçalo do Amarante).
    /// The rest are the usual times and differ by campus, so the app lets you edit them.
    static let ifrn = BellTable(shifts: [
        "M": make(["07:00", "07:45", "08:50", "09:35", "10:30", "11:15"]),
        "V": make(["13:00", "13:45", "14:50", "15:35", "16:30", "17:15"]),
        "N": make(["18:45", "19:30", "20:25", "21:10"]),
    ])

    private static func make(_ starts: [String]) -> [Slot] {
        starts.map {
            let parts = $0.split(separator: ":").compactMap { Int($0) }
            let start = parts[0] * 60 + parts[1]
            return Slot(start: start, end: start + 45)
        }
    }
}

enum CourseName {
    /// "TEC.0025 - Banco de Dados - Graduação [60 h/80 Aulas]" → "Banco de Dados"
    static func clean(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        s = s.replacingOccurrences(of: #"^(\d+\s*-\s*)?[A-Z]{2,}\.?\d+\s*-\s*"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s*[\[\(][^\]\)]*(h/|Aulas)[^\]\)]*[\]\)]\s*$"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+-\s+(Graduação|Médio|Técnico|Superior).*$"#, with: "", options: .regularExpression)
        return s.isEmpty ? raw : s
    }
}
