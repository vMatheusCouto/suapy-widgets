import Foundation

struct Meeting: Sendable, Equatable {
    var weekday: Int  // 1 = Sunday … 7 = Saturday, same as Calendar
    var shift: String
    var slots: ClosedRange<Int>
}

enum ScheduleCode {
    /// Parses "2V34 / 4V56". Consecutive slots become one meeting; "2V1245" becomes two.
    static func parse(_ code: String) -> [Meeting] {
        code.uppercased().matches(of: /\b([1-7]+)([MVN])([1-9]+)\b/).flatMap { match in
            let slots = Set(match.3.compactMap(\.wholeNumberValue)).sorted()
            var runs: [ClosedRange<Int>] = []
            for slot in slots {
                if let last = runs.last, last.upperBound + 1 == slot {
                    runs[runs.count - 1] = last.lowerBound...slot
                } else {
                    runs.append(slot...slot)
                }
            }
            return match.1.compactMap(\.wholeNumberValue).flatMap { day in
                runs.map { Meeting(weekday: day, shift: String(match.2), slots: $0) }
            }
        }
    }
}

/// One concrete class on one concrete day.
struct Lesson: Sendable, Equatable, Identifiable {
    var course: Course
    var start: Date
    var end: Date
    var id: String { "\(course.id)-\(start.timeIntervalSince1970)" }

    func isOngoing(at now: Date) -> Bool { start <= now && now < end }
}

struct Schedule: Sendable {
    var snapshot: Snapshot
    var bells: BellTable
    var calendar = Calendar.current

    /// All lessons on a calendar day, ignoring term dates when `ignoringTerm` is set.
    func lessons(on day: Date, ignoringTerm: Bool = false) -> [Lesson] {
        let midnight = calendar.startOfDay(for: day)
        if !ignoringTerm {
            if let start = snapshot.termStart, midnight < calendar.startOfDay(for: start) { return [] }
            if let end = snapshot.termEnd, midnight > calendar.startOfDay(for: end) { return [] }
        }
        let weekday = calendar.component(.weekday, from: midnight)
        return snapshot.courses.flatMap { course in
            ScheduleCode.parse(course.scheduleCode)
                .filter { $0.weekday == weekday }
                .compactMap { lesson(course, $0, midnight) }
        }
        .sorted { ($0.start, $0.course.name) < ($1.start, $1.course.name) }
    }

    /// Lessons that have not ended yet, over the next `days` days.
    func upcoming(from now: Date, days: Int = 14) -> [Lesson] {
        (0..<days).flatMap { lessons(on: day(now, plus: $0)) }.filter { $0.end > now }
    }

    /// Today if any class is left, otherwise the next day that has classes.
    func focusDay(from now: Date) -> Date? {
        upcoming(from: now).first.map { calendar.startOfDay(for: $0.start) }
    }

    func isOutsideTerm(at now: Date) -> Bool {
        let today = calendar.startOfDay(for: now)
        if let start = snapshot.termStart, today < calendar.startOfDay(for: start) { return true }
        if let end = snapshot.termEnd, today > calendar.startOfDay(for: end) { return true }
        return false
    }

    /// The Monday-to-Friday template week (plus weekend days that have classes).
    func week(containing now: Date) -> [(day: Date, lessons: [Lesson])] {
        let weekday = calendar.component(.weekday, from: now)
        // On Sunday show the week ahead.
        let monday = day(now, plus: weekday == 1 ? 1 : 2 - weekday)
        return (0..<7).map { offset in
            let date = day(monday, plus: offset)
            return (date, lessons(on: date, ignoringTerm: true))
        }
        .enumerated().filter { $0.offset < 5 || !$0.element.1.isEmpty }.map(\.element)
    }

    func assessments(from now: Date) -> [Assessment] {
        let today = calendar.startOfDay(for: now)
        return snapshot.assessments.filter { $0.date >= today }.sorted { $0.date < $1.date }
    }

    /// Courses whose SUAP code could not be fully placed on the clock.
    var unresolved: [Course] {
        snapshot.courses.filter { course in
            guard !course.scheduleCode.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
            let meetings = ScheduleCode.parse(course.scheduleCode)
            return meetings.isEmpty || meetings.contains { m in
                m.slots.contains { bells.slot(m.shift, $0) == nil }
            }
        }
    }

    /// Moments when a widget's content changes: now, class boundaries and midnights.
    func timelineDates(from now: Date, days: Int = 2) -> [Date] {
        var dates: Set<Date> = [now]
        for offset in 0..<days {
            for lesson in lessons(on: day(now, plus: offset)) {
                dates.formUnion([lesson.start, lesson.end])
            }
            dates.insert(calendar.startOfDay(for: day(now, plus: offset + 1)))
        }
        return dates.filter { $0 >= now }.sorted()
    }

    private func day(_ date: Date, plus days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: date))!
    }

    private func lesson(_ course: Course, _ meeting: Meeting, _ midnight: Date) -> Lesson? {
        let slots = meeting.slots.compactMap { bells.slot(meeting.shift, $0) }
        guard let first = slots.first, let last = slots.last, first.start < last.end,
              let start = time(first.start, midnight), let end = time(last.end, midnight) else { return nil }
        return Lesson(course: course, start: start, end: end)
    }

    private func time(_ minutes: Int, _ midnight: Date) -> Date? {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: midnight)
    }
}
