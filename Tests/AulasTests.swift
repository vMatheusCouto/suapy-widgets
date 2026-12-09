import AppKit
import Foundation
import SwiftUI
import Testing

private func at(_ text: String) -> Date {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return f.date(from: text)!
}

// 2026-12-07 is a Monday.
@Suite struct ScheduleTests {
    @Test func parsesCodes() {
        #expect(ScheduleCode.parse("2V34 / 4V56") == [
            Meeting(weekday: 2, shift: "V", slots: 3...4), Meeting(weekday: 4, shift: "V", slots: 5...6)])
        #expect(ScheduleCode.parse("23n12").map(\.weekday) == [2, 3])
        #expect(ScheduleCode.parse("2M1245").map(\.slots) == [1...2, 4...5])
        #expect(ScheduleCode.parse("lixo / 2M12INVALIDO").isEmpty)
        #expect(ScheduleCode.parse("").isEmpty)
    }

    @Test func placesLessonsOnTheClock() {
        let lessons = Schedule.sample().lessons(on: at("2026-12-07 00:00"))
        #expect(lessons.map(\.start) == [at("2026-12-07 14:50"), at("2026-12-07 16:30")])
        #expect(lessons.map(\.end) == [at("2026-12-07 16:20"), at("2026-12-07 18:00")])
    }

    @Test func upcomingIncludesOngoingAndSkipsFinished() {
        let s = Schedule.sample()
        #expect(s.upcoming(from: at("2026-12-07 15:00")).first?.course.name == "Banco de Dados")
        #expect(s.upcoming(from: at("2026-12-07 16:20")).first?.course.name == "Cálculo Diferencial")
        // Friday night rolls over the weekend.
        #expect(s.focusDay(from: at("2026-12-11 20:00")) == at("2026-12-14 00:00"))
    }

    @Test func respectsTermDates() {
        var s = Schedule.sample()
        s.snapshot.termEnd = at("2026-12-08 00:00")
        #expect(s.lessons(on: at("2026-12-08 10:00")).count == 2)
        #expect(s.lessons(on: at("2026-12-09 10:00")).isEmpty)
        #expect(s.isOutsideTerm(at: at("2026-12-09 10:00")))
        #expect(s.upcoming(from: at("2026-12-09 10:00")).isEmpty)
    }

    @Test func weekIsMondayToFriday() {
        let s = Schedule.sample()
        #expect(s.week(containing: at("2026-12-09 12:00")).map(\.day).first == at("2026-12-07 00:00"))
        #expect(s.week(containing: at("2026-12-12 12:00")).map(\.day).first == at("2026-12-07 00:00"))
        #expect(s.week(containing: at("2026-12-13 12:00")).map(\.day).first == at("2026-12-14 00:00"))
        #expect(s.week(containing: at("2026-12-09 12:00")).count == 5)
    }

    @Test func timelineChangesAtClassBoundaries() {
        let dates = Schedule.sample().timelineDates(from: at("2026-12-07 15:00"), days: 1)
        #expect(dates == ["2026-12-07 15:00", "2026-12-07 16:20", "2026-12-07 16:30", "2026-12-07 18:00", "2026-12-08 00:00"].map(at))
    }

    @Test func flagsUnknownSlots() {
        var s = Schedule.sample()
        #expect(s.unresolved.isEmpty)
        s.snapshot.courses[0].scheduleCode = "2M9"
        #expect(s.unresolved.map(\.id) == ["1"])
    }

    @Test func cleansNames() {
        #expect(CourseName.clean("TEC.0025 - Banco de Dados - Graduação [60 h/80 Aulas]") == "Banco de Dados")
        #expect(CourseName.clean("Cálculo") == "Cálculo")
    }
}

@Suite struct HistoryTests {
    private let now = at("2026-12-09 15:00")  // Wednesday

    @Test func gridEndsThisWeek() {
        let grid = HistoryGrid(records: [], weeks: 21, now: now)
        #expect(grid.weeks.count == 21)
        #expect(grid.weeks.last?.first?.date == at("2026-12-06 00:00"))
        #expect(grid.weeks.last?.map(\.isFuture) == [false, false, false, false, true, true, true])
        #expect(grid.attended == 0 && grid.streak == 0)
    }

    @Test func levelsAbsencesAndStreak() {
        let grid = HistoryGrid(records: [
            DayRecord(date: at("2026-12-03 00:00"), classes: 4, absences: 4),
            DayRecord(date: at("2026-12-07 00:00"), classes: 2, absences: 0),
            DayRecord(date: at("2026-12-08 00:00"), classes: 8, absences: 0),
            DayRecord(date: at("2026-12-10 00:00"), classes: 4, absences: 4),  // future: ignored
        ], weeks: 2, now: now)
        #expect(grid.weeks[0][4].level == 0)
        #expect(grid.weeks[0][4].record?.absences == 4)
        #expect(grid.weeks[1][1].level == 1)
        #expect(grid.weeks[1][2].level == 4)
        #expect(grid.weeks[1][4].record == nil)
        #expect(grid.attended == 10)
        #expect(grid.streak == 2)
    }

    @Test func readsSnapshotsSavedBeforeHistoryExisted() throws {
        var old = Schedule.sample().snapshot
        old.history = nil
        let data = try JSONEncoder().encode(old)
        #expect(!String(decoding: data, as: UTF8.self).contains("history"))
        #expect(try JSONDecoder().decode(Snapshot.self, from: data).history == nil)
    }
}

/// Writes PNGs of every widget so the design can be inspected without adding them to the desktop.
@Suite @MainActor struct Renders {
    @Test func renderAll() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "AulasRenders")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let now = at("2026-12-09 15:10")
        let s = Schedule.sample(now: now)
        let small = CGSize(width: 165, height: 165), medium = CGSize(width: 345, height: 165)
        let large = CGSize(width: 345, height: 354), xl = CGSize(width: 715, height: 354)
        for scheme in [ColorScheme.light, .dark] {
            func draw(_ name: String, _ size: CGSize, _ view: some View) throws {
                let framed = view.padding(16).frame(width: size.width, height: size.height)
                    .background(scheme == .dark ? Color(white: 0.12) : .white).environment(\.colorScheme, scheme)
                let renderer = ImageRenderer(content: framed)
                renderer.scale = 2
                let image = try #require(renderer.cgImage)
                let png = try #require(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                try png.write(to: dir.appending(path: "\(name)-\(scheme == .dark ? "dark" : "light").png"))
            }
            try draw("1next-s", small, NextClassView(schedule: s, now: now))
            try draw("2next-m", medium, NextClassView(schedule: s, now: at("2026-12-09 12:00"), showsFollowing: true))
            try draw("3day-m", medium, DayView(schedule: s, now: now, limit: 2))
            try draw("4day-l", large, DayView(schedule: s, now: now, limit: 6))
            try draw("5week-l", large, WeekView(schedule: s, now: now, showsRooms: false))
            try draw("6week-xl", xl, WeekView(schedule: s, now: now, showsRooms: true))
            try draw("7exam-s", small, AssessmentsView(schedule: s, now: now, limit: 1))
            try draw("8exam-m", medium, AssessmentsView(schedule: s, now: now, limit: 2))
            try draw("9grades-m", medium, GradesView(schedule: s, limit: 3))
            try draw("11history-s", small, HistoryView(schedule: s, now: now, isCompact: true))
            try draw("12history-m", medium, HistoryView(schedule: s, now: now, isCompact: false))
            try draw("10grades-l", large, GradesView(schedule: s, limit: 8))
        }
        print("RENDERS \(dir.path)")
    }
}
