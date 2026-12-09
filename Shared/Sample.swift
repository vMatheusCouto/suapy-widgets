import Foundation

extension Schedule {
    /// Invented data for the widget gallery and tests. Never saved.
    static func sample(now: Date = .now) -> Schedule {
        func inDays(_ n: Int) -> Date {
            Calendar.current.date(byAdding: .day, value: n, to: Calendar.current.startOfDay(for: now))!
        }
        func course(_ id: String, _ name: String, _ room: String, _ code: String) -> Course {
            Course(id: id, name: name, rooms: [room], scheduleCode: code)
        }
        func grade(_ name: String, _ absences: Int, _ attendance: Double, _ average: String?) -> Grade {
            Grade(id: name, name: name, absences: absences, attendance: attendance, average: average, status: "Cursando")
        }
        return Schedule(snapshot: Snapshot(
            period: "2026.2", updatedAt: now, termStart: nil, termEnd: nil,
            courses: [
                course("1", "Banco de Dados", "Lab 03", "2V34 / 4V12"),
                course("2", "Cálculo Diferencial", "Sala 12", "2V56 / 4V34"),
                course("3", "Estrutura de Dados", "Lab 01", "3V34 / 5V34"),
                course("4", "Engenharia de Software", "Sala 08", "3V56 / 6V34"),
                course("5", "Redes de Computadores", "Lab 02", "4V56 / 6V56"),
            ],
            grades: [
                grade("Banco de Dados", 2, 97, "85"),
                grade("Cálculo Diferencial", 18, 77, "62"),
                grade("Estrutura de Dados", 4, 94, "91"),
                grade("Engenharia de Software", 22, 72, "70"),
                grade("Redes de Computadores", 0, 100, nil),
            ],
            assessments: [
                Assessment(id: "a", title: "Prova 2", course: "Cálculo Diferencial", date: inDays(2)),
                Assessment(id: "b", title: "Seminário", course: "Engenharia de Software", date: inDays(5)),
                Assessment(id: "c", title: "Projeto final", course: "Banco de Dados", date: inDays(9)),
            ],
            history: (0..<170).compactMap { ago in
                let day = inDays(-ago)
                let weekday = Calendar.current.component(.weekday, from: day)
                guard (2...6).contains(weekday), ago % 23 != 5 else { return nil }
                let classes = [2, 4, 4, 6, 2][weekday - 2]
                return DayRecord(date: day, classes: classes, absences: ago % 31 == 20 ? classes : ago % 37 == 14 ? 2 : 0)
            }), bells: .ifrn)
    }
}
