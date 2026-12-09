import SwiftUI
import WidgetKit

@main
struct AulasWidgets: WidgetBundle {
    var body: some Widget {
        NextClassWidget()
        DayWidget()
        WeekWidget()
        AssessmentsWidget()
        GradesWidget()
        HistoryWidget()
    }
}

struct Entry: TimelineEntry {
    var date: Date
    /// nil when nobody has signed in yet.
    var schedule: Schedule?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, schedule: .sample())
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void) {
        let saved = Store.loadSchedule()
        completion(Entry(date: .now, schedule: context.isPreview ? saved ?? .sample() : saved))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void) {
        guard let schedule = Store.loadSchedule() else {
            // The app reloads timelines as soon as it saves data.
            completion(Timeline(entries: [Entry(date: .now, schedule: nil)], policy: .never))
            return
        }
        let entries = schedule.timelineDates(from: .now).map { Entry(date: $0, schedule: schedule) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct EntryView<Content: View>: View {
    var entry: Entry
    @ViewBuilder var content: (Schedule, WidgetFamily) -> Content
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if let schedule = entry.schedule {
                content(schedule, family)
            } else {
                SignedOutView()
            }
        }
        .containerBackground(.background, for: .widget)
    }
}

struct NextClassWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextClass", provider: Provider()) { entry in
            EntryView(entry: entry) { NextClassView(schedule: $0, now: entry.date, showsFollowing: $1 != .systemSmall) }
        }
        .configurationDisplayName("Próxima aula")
        .description("A aula de agora ou a próxima, com sala e horário.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Day", provider: Provider()) { entry in
            EntryView(entry: entry) { DayView(schedule: $0, now: entry.date, limit: $1 == .systemLarge ? 6 : 2) }
        }
        .configurationDisplayName("Aulas do dia")
        .description("As aulas de hoje ou do próximo dia letivo.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Week", provider: Provider()) { entry in
            EntryView(entry: entry) { WeekView(schedule: $0, now: entry.date, showsRooms: $1 == .systemExtraLarge) }
        }
        .configurationDisplayName("Semana")
        .description("Sua grade de horários completa.")
        .supportedFamilies([.systemLarge, .systemExtraLarge])
    }
}

struct AssessmentsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Assessments", provider: Provider()) { entry in
            EntryView(entry: entry) { AssessmentsView(schedule: $0, now: entry.date, limit: $1 == .systemSmall ? 1 : 2) }
        }
        .configurationDisplayName("Avaliações")
        .description("Suas próximas provas e trabalhos.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct GradesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Grades", provider: Provider()) { entry in
            EntryView(entry: entry) { GradesView(schedule: $0, limit: $1 == .systemLarge ? 8 : 3) }
        }
        .configurationDisplayName("Frequência e notas")
        .description("Presença, faltas e médias por disciplina.")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct HistoryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "History", provider: Provider()) { entry in
            EntryView(entry: entry) { HistoryView(schedule: $0, now: entry.date, isCompact: $1 == .systemSmall) }
        }
        .configurationDisplayName("Histórico de aulas")
        .description("Suas aulas dia a dia, no estilo do GitHub. Contorno vermelho indica falta.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
