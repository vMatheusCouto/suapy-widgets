import SwiftUI
import WidgetKit

// MARK: - Shared pieces

enum Palette {
    private static let colors: [Color] = [.blue, .orange, .green, .purple, .pink, .teal, .indigo, .brown]

    /// Distinct color per course, stable as long as the course list is.
    static func color(_ course: Course, in schedule: Schedule) -> Color {
        let names = Set(schedule.snapshot.courses.map(\.name)).sorted()
        return colors[(names.firstIndex(of: course.name) ?? 0) % colors.count]
    }

    static func attendance(_ value: Double) -> Color {
        value < 75 ? .red : value < 80 ? .orange : .green
    }
}

extension Date {
    var clock: String { formatted(.dateTime.hour().minute()) }

    /// "Hoje", "Amanhã" or "seg., 14 de dez."
    func dayLabel(from now: Date) -> String {
        switch daysAway(from: now) {
        case 0: "Hoje"
        case 1: "Amanhã"
        default: formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(Locale(identifier: "pt_BR")))
        }
    }

    func daysAway(from now: Date) -> Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: self)).day ?? 0
    }
}

struct MessageView: View {
    var symbol: String
    var title: String
    var detail: String?

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(title).font(.headline)
            if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct SignedOutView: View {
    var body: some View {
        MessageView(symbol: "person.crop.circle.badge.questionmark", title: "Sem dados", detail: "Entre no SUAP pelo app Aulas")
    }
}

struct NoClassesView: View {
    var schedule: Schedule
    var now: Date

    var body: some View {
        if schedule.isOutsideTerm(at: now) {
            MessageView(symbol: "sun.max", title: "Fora do período letivo")
        } else {
            MessageView(symbol: "calendar", title: "Sem aulas à vista")
        }
    }
}

struct LessonRow: View {
    var lesson: Lesson
    var schedule: Schedule
    var now: Date

    var body: some View {
        HStack(spacing: 8) {
            Capsule().fill(Palette.color(lesson.course, in: schedule)).frame(width: 4).widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                Text(lesson.course.name).font(.callout.weight(.semibold)).lineLimit(1)
                HStack(spacing: 6) {
                    Text("\(lesson.start.clock)–\(lesson.end.clock)").monospacedDigit()
                    if let room = lesson.course.room { Text(room).lineLimit(1) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if lesson.isOngoing(at: now) {
                Text("Agora").font(.caption.weight(.semibold))
                    .foregroundStyle(Palette.color(lesson.course, in: schedule)).widgetAccentable()
            }
        }
        .frame(maxHeight: 36)
        .opacity(lesson.end <= now ? 0.45 : 1)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Next class

struct NextClassView: View {
    var schedule: Schedule
    var now: Date
    var showsFollowing = false

    var body: some View {
        let upcoming = schedule.upcoming(from: now)
        if let lesson = upcoming.first {
            HStack(alignment: .top, spacing: 16) {
                hero(lesson)
                if showsFollowing {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        let rest = upcoming.dropFirst().prefix(2)
                        ForEach(Array(rest)) { next in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(next.start.dayLabel(from: now)).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
                                LessonRow(lesson: next, schedule: schedule, now: now)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        } else {
            NoClassesView(schedule: schedule, now: now)
        }
    }

    private func hero(_ lesson: Lesson) -> some View {
        let color = Palette.color(lesson.course, in: schedule)
        let ongoing = lesson.isOngoing(at: now)
        return VStack(alignment: .leading, spacing: 4) {
            Text(ongoing ? "Agora" : lesson.start.dayLabel(from: now))
                .font(.caption.weight(.semibold)).foregroundStyle(color).widgetAccentable()
            Text(lesson.course.name).font(.headline).lineLimit(3).minimumScaleFactor(0.85)
            Spacer(minLength: 0)
            if let room = lesson.course.room {
                Label(room, systemImage: "mappin.and.ellipse").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            if ongoing {
                ProgressView(timerInterval: lesson.start...lesson.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(color).widgetAccentable()
                Text("até \(lesson.end.clock)").font(.callout.weight(.medium)).monospacedDigit()
            } else {
                Text("\(lesson.start.clock)–\(lesson.end.clock)").font(.callout.weight(.medium)).monospacedDigit()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Day

struct DayView: View {
    var schedule: Schedule
    var now: Date
    var limit: Int

    var body: some View {
        if let day = schedule.focusDay(from: now) {
            let all = schedule.lessons(on: day)
            // When space is short, drop finished classes first.
            let shown = all.count <= limit ? all : Array(all.filter { $0.end > now }.prefix(limit))
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(day.dayLabel(from: now)).font(.headline)
                    Spacer()
                    Text(all.count == 1 ? "1 aula" : "\(all.count) aulas").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(shown) { LessonRow(lesson: $0, schedule: schedule, now: now) }
                Spacer(minLength: 0)
            }
        } else {
            NoClassesView(schedule: schedule, now: now)
        }
    }
}

// MARK: - Week

struct WeekView: View {
    var schedule: Schedule
    var now: Date
    var showsRooms: Bool

    private struct Hours { var first: Int; var last: Int }

    var body: some View {
        let week = schedule.week(containing: now)
        if let hours = hours(week.flatMap(\.lessons)) {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Color.clear.frame(width: 20, height: 1)
                    ForEach(week, id: \.day) { column in
                        let isToday = Calendar.current.isDate(column.day, inSameDayAs: now)
                        Text(column.day.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "pt_BR")))
                            .replacingOccurrences(of: ".", with: ""))
                            .font(.caption.weight(isToday ? .bold : .regular))
                            .foregroundStyle(isToday ? Color.accentColor : .secondary)
                            .frame(maxWidth: .infinity)
                            .widgetAccentable(isToday)
                    }
                }
                GeometryReader { geo in
                    let unit = geo.size.height / CGFloat(hours.last - hours.first)
                    ZStack(alignment: .topLeading) {
                        ForEach(hours.first..<hours.last, id: \.self) { hour in
                            HStack(alignment: .top, spacing: 4) {
                                Text("\(hour)").font(.system(size: 9)).monospacedDigit()
                                    .foregroundStyle(.secondary).frame(width: 20, alignment: .trailing)
                                Rectangle().fill(.quaternary).frame(height: 0.5)
                            }
                            .offset(y: CGFloat(hour - hours.first) * unit)
                        }
                        HStack(spacing: 4) {
                            Color.clear.frame(width: 20)
                            ForEach(week, id: \.day) { column in
                                ZStack(alignment: .top) {
                                    Color.clear
                                    ForEach(column.lessons) { block($0, unit: unit, firstHour: hours.first) }
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                    }
                }
            }
        } else {
            MessageView(symbol: "calendar", title: "Nenhum horário cadastrado")
        }
    }

    private func block(_ lesson: Lesson, unit: CGFloat, firstHour: Int) -> some View {
        let color = Palette.color(lesson.course, in: schedule)
        let height = max(CGFloat(lesson.end.timeIntervalSince(lesson.start) / 3600) * unit - 2, 10)
        return VStack(alignment: .leading, spacing: 1) {
            Text(lesson.course.name).font(.system(size: 10, weight: .semibold).width(showsRooms ? .standard : .compressed))
            if showsRooms, height > 34, let room = lesson.course.room {
                Text(room).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.leading, 7).padding([.vertical, .trailing], 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: height, alignment: .topLeading)
        .background(color.opacity(lesson.isOngoing(at: now) ? 0.4 : 0.18))
        .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 3).widgetAccentable() }
        .clipShape(.rect(cornerRadius: 5))
        .offset(y: (hour(lesson.start) - CGFloat(firstHour)) * unit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(lesson.course.name), \(lesson.start.clock) a \(lesson.end.clock)")
    }

    private func hour(_ date: Date) -> CGFloat {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return CGFloat(parts.hour ?? 0) + CGFloat(parts.minute ?? 0) / 60
    }

    private func hours(_ lessons: [Lesson]) -> Hours? {
        guard let first = lessons.map({ hour($0.start) }).min(), let last = lessons.map({ hour($0.end) }).max() else { return nil }
        return Hours(first: Int(first), last: max(Int(last.rounded(.up)), Int(first) + 1))
    }
}

// MARK: - Assessments

struct AssessmentsView: View {
    var schedule: Schedule
    var now: Date
    var limit: Int

    var body: some View {
        let items = schedule.assessments(from: now)
        if items.isEmpty {
            MessageView(symbol: "checkmark.circle", title: "Nenhuma avaliação")
        } else if limit == 1, let next = items.first {
            VStack(alignment: .leading, spacing: 2) {
                countdown(next)
                Spacer(minLength: 0)
                Text(next.title).font(.headline).lineLimit(2)
                Text(next.course).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Avaliações").font(.headline)
                ForEach(items.prefix(limit)) { item in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title).font(.callout.weight(.semibold)).lineLimit(1)
                            Text(item.course).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        Text(item.date.dayLabel(from: now)).font(.caption.weight(.medium)).monospacedDigit()
                            .foregroundStyle(urgency(item)).widgetAccentable()
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder private func countdown(_ item: Assessment) -> some View {
        let days = item.date.daysAway(from: now)
        if days < 2 {
            Text(item.date.dayLabel(from: now)).font(.title2.bold()).foregroundStyle(urgency(item)).widgetAccentable()
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(days)").font(.system(size: 40, weight: .bold, design: .rounded)).foregroundStyle(urgency(item))
                Text("dias").font(.callout).foregroundStyle(.secondary)
            }
            .widgetAccentable()
        }
    }

    private func urgency(_ item: Assessment) -> Color {
        let days = item.date.daysAway(from: now)
        return days < 2 ? .red : days < 4 ? .orange : .primary
    }
}

// MARK: - Attendance and grades

struct GradesView: View {
    var schedule: Schedule
    var limit: Int

    var body: some View {
        // Lowest attendance first, so what is cut off is what matters least.
        let grades = schedule.snapshot.grades.sorted { ($0.attendance ?? 101) < ($1.attendance ?? 101) }
        if grades.isEmpty {
            MessageView(symbol: "chart.bar", title: "Boletim vazio")
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Frequência").font(.headline)
                    Spacer()
                    Text("Média").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(grades.prefix(limit)) { row($0) }
                Spacer(minLength: 0)
            }
        }
    }

    private func row(_ grade: Grade) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(grade.name).font(.caption.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    if let absences = grade.absences {
                        Text(absences == 1 ? "1 falta" : "\(absences) faltas").font(.caption2).foregroundStyle(.secondary)
                    }
                    if let value = grade.attendance {
                        Text("\(Int(value.rounded(.down)))%").font(.caption2.weight(.medium)).monospacedDigit()
                    }
                }
                bar(grade.attendance)
            }
            Text(grade.average ?? "–").font(.callout.weight(.semibold)).monospacedDigit().frame(width: 34, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func bar(_ value: Double?) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                if let value {
                    Capsule().fill(Palette.attendance(value))
                        .frame(width: geo.size.width * min(max(value / 100, 0), 1)).widgetAccentable()
                }
                // IFRN's 75% minimum.
                Rectangle().fill(.primary.opacity(0.5)).frame(width: 1).offset(x: geo.size.width * 0.75)
            }
        }
        .frame(height: 5)
    }
}
