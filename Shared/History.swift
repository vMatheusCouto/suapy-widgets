import SwiftUI
import WidgetKit

/// Classes recorded in SUAP on one day, across all courses.
struct DayRecord: Codable, Sendable, Equatable {
    var date: Date  // start of day
    var classes: Int
    var absences: Int

    var attended: Int { max(classes - absences, 0) }
}

/// A GitHub-style grid: one column per week, Sunday to Saturday, ending this week.
struct HistoryGrid: Sendable {
    struct Cell: Sendable, Equatable {
        var date: Date
        var record: DayRecord?
        /// 0 (nothing attended) to 4, relative to the busiest day shown.
        var level: Int
        var isFuture: Bool
    }

    var weeks: [[Cell]]
    var attended: Int
    /// Recorded class days in a row, up to the latest, without an absence.
    var streak: Int

    init(records: [DayRecord], weeks count: Int, now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let sunday = 1 - calendar.component(.weekday, from: today) - (count - 1) * 7
        let days = (0..<count * 7).map { calendar.date(byAdding: .day, value: sunday + $0, to: today)! }
        let past = records.filter { $0.date <= today && $0.classes > 0 }
        let byDay = Dictionary(past.map { (calendar.startOfDay(for: $0.date), $0) }) { first, _ in first }
        let shown = days.compactMap { byDay[$0] }
        let busiest = max(shown.map(\.attended).max() ?? 0, 1)

        let cells = days.map { day in
            let record = byDay[day]
            let level = record.map { ($0.attended * 4 + busiest - 1) / busiest } ?? 0
            return Cell(date: day, record: record, level: level, isFuture: day > today)
        }
        weeks = stride(from: 0, to: cells.count, by: 7).map { Array(cells[$0..<$0 + 7]) }
        attended = shown.map(\.attended).reduce(0, +)
        streak = past.sorted { $0.date > $1.date }.prefix { $0.absences == 0 }.count
    }
}

struct HistoryView: View {
    var schedule: Schedule
    var now: Date
    var isCompact: Bool

    private let gap: CGFloat = 3
    private let labelWidth: CGFloat = 24
    private let monthHeight: CGFloat = 14
    private var locale: Locale { Locale(identifier: "pt_BR") }

    var body: some View {
        if let records = schedule.snapshot.history {
            let grid = HistoryGrid(records: records, weeks: isCompact ? 10 : 21, now: now)
            VStack(alignment: .leading, spacing: 6) {
                header(grid)
                GeometryReader { geo in
                    let left = isCompact ? 0 : labelWidth, top = isCompact ? 0 : monthHeight
                    let pitch = min((geo.size.width - left + gap) / CGFloat(grid.weeks.count), (geo.size.height - top + gap) / 7)
                    HStack(alignment: .top, spacing: 0) {
                        if !isCompact { weekdayLabels(pitch) }
                        VStack(alignment: .leading, spacing: 0) {
                            if !isCompact { monthLabels(grid, pitch) }
                            squares(grid, pitch)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(grid.attended) aulas assistidas, \(grid.streak) dias de aula sem faltar")
            }
        } else {
            MessageView(symbol: "square.grid.3x3", title: "Histórico indisponível")
        }
    }

    @ViewBuilder private func header(_ grid: HistoryGrid) -> some View {
        let total = grid.attended == 1 ? "1 aula assistida" : "\(grid.attended) aulas assistidas"
        let streak = Label(grid.streak == 1 ? "1 dia sem faltar" : "\(grid.streak) dias sem faltar", systemImage: "flame.fill")
        if isCompact {
            VStack(alignment: .leading, spacing: 1) {
                Text(total).font(.subheadline.weight(.semibold))
                streak.font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.8)
        } else {
            HStack(alignment: .firstTextBaseline) {
                Text(total).font(.headline)
                Spacer()
                streak.font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func weekdayLabels(_ pitch: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach([(1, "seg"), (3, "qua"), (5, "sex")], id: \.0) { row, name in
                Text(name).font(.system(size: 9)).foregroundStyle(.secondary)
                    .frame(height: pitch - gap).offset(y: monthHeight + CGFloat(row) * pitch)
            }
        }
        .frame(width: labelWidth)
    }

    private func monthLabels(_ grid: HistoryGrid, _ pitch: CGFloat) -> some View {
        let starts = monthStarts(grid)
        return ZStack(alignment: .topLeading) {
            ForEach(starts, id: \.self) { column in
                Text(grid.weeks[column][0].date.formatted(.dateTime.month(.abbreviated).locale(locale)).replacingOccurrences(of: ".", with: ""))
                    .font(.system(size: 9)).foregroundStyle(.secondary).fixedSize()
                    .offset(x: CGFloat(column) * pitch)
            }
        }
        .frame(height: monthHeight, alignment: .topLeading)
    }

    /// Columns where a month begins, leaving out labels that would touch or overflow.
    private func monthStarts(_ grid: HistoryGrid) -> [Int] {
        let months = grid.weeks.map { Calendar.current.component(.month, from: $0[0].date) }
        let starts = months.indices.filter { $0 == 0 || months[$0] != months[$0 - 1] }
        return starts.enumerated().filter { index, column in
            let next = index + 1 < starts.count ? starts[index + 1] : months.count
            return next - column >= 2
        }.map(\.element)
    }

    private func squares(_ grid: HistoryGrid, _ pitch: CGFloat) -> some View {
        HStack(alignment: .top, spacing: gap) {
            ForEach(grid.weeks.indices, id: \.self) { column in
                VStack(spacing: gap) {
                    ForEach(grid.weeks[column], id: \.date) { square($0, size: pitch - gap) }
                }
            }
        }
    }

    private func square(_ cell: HistoryGrid.Cell, size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.22)
        let missed = (cell.record?.absences ?? 0) > 0
        return ZStack {
            shape.fill(.primary.opacity(0.08))
            // Opacity, not hue, carries the level, so it survives the desktop's tinted mode.
            if cell.level > 0 { shape.fill(.green.opacity([0, 0.3, 0.5, 0.75, 1][cell.level])).widgetAccentable() }
            // An outline, not just color, marks an absence.
            if missed { shape.strokeBorder(.red, lineWidth: 1.5) }
        }
        .frame(width: size, height: size)
        .opacity(cell.isFuture ? 0 : 1)
    }
}
