import Foundation

struct Tokens: Codable, Sendable, Equatable {
    var base: URL
    var access: String
    var refresh: String
}

enum SUAPError: LocalizedError {
    case invalidCredentials, sessionExpired, invalidServer, http(Int), unexpectedResponse

    var errorDescription: String? {
        switch self {
        case .invalidCredentials: "Matrícula ou senha incorreta."
        case .sessionExpired: "Sua sessão no SUAP expirou. Entre novamente."
        case .invalidServer: "O endereço do SUAP precisa começar com https://."
        case .http(let code): "O SUAP respondeu com o erro \(code). Tente de novo mais tarde."
        case .unexpectedResponse: "O SUAP respondeu em um formato inesperado."
        }
    }
}

/// Minimal read-only SUAP client. Endpoints follow suapy and SUAP's OpenAPI schema.
actor SUAPClient {
    private(set) var tokens: Tokens
    private let onRotate: @Sendable (Tokens) -> Void

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
    }()

    init(tokens: Tokens, onRotate: @escaping @Sendable (Tokens) -> Void) {
        self.tokens = tokens
        self.onRotate = onRotate
    }

    static func login(server: String, user: String, password: String) async throws -> Tokens {
        guard let base = URL(string: server.trimmingCharacters(in: .whitespaces)), base.scheme == "https", base.host() != nil,
              base.user() == nil, base.query() == nil else { throw SUAPError.invalidServer }
        struct Pair: Decodable { var access: String; var refresh: String }
        let (data, status) = try await post(base.appending(path: "api/token/pair"), ["username": user, "password": password])
        if status == 401 || status == 403 { throw SUAPError.invalidCredentials }
        let pair: Pair = try decode(data, status)
        return Tokens(base: base, access: pair.access, refresh: pair.refresh)
    }

    func fetchSnapshot(now: Date = .now) async throws -> Snapshot {
        let periods: [PeriodDTO] = try await list("api/ensino/meus-periodos-letivos/")
        let sorted = periods.sorted { ($0.ano_letivo, $0.periodo_letivo) > ($1.ano_letivo, $1.periodo_letivo) }
        guard var period = sorted.first else { throw SUAPError.unexpectedResponse }
        var term = await termDates(period)
        // The newest period may be enrolled but not started; stay on the previous one until it does.
        if let start = term?.start, start > now, sorted.count > 1 {
            let previousTerm = await termDates(sorted[1])
            if let end = previousTerm?.end, end >= Calendar.current.startOfDay(for: now) {
                period = sorted[1]
                term = previousTerm
            }
        }

        let path = "\(period.ano_letivo)/\(period.periodo_letivo)/"
        let classes: [ClassDTO] = try await list("api/ensino/minhas-turmas-virtuais/" + path)
        let report: [ReportDTO] = try await list("api/ensino/meu-boletim/" + path)
        let assessments: [AssessmentDTO] = try await list("api/ensino/minhas-proximas-avaliacoes/")

        let history = try await history(now: now)

        return Snapshot(
            period: "\(period.ano_letivo).\(period.periodo_letivo)",
            updatedAt: now,
            termStart: term?.start,
            termEnd: term?.end,
            courses: classes.enumerated().map { index, item in
                Course(id: item.id?.text ?? "\(index)",
                       name: CourseName.clean(item.descricao ?? item.sigla ?? "Disciplina"),
                       rooms: item.locais_de_aula ?? [],
                       scheduleCode: item.horarios_de_aula ?? "")
            },
            grades: report.enumerated().map { index, item in
                Grade(id: item.codigo_diario?.text ?? "\(index)",
                      name: CourseName.clean(item.disciplina ?? "Disciplina"),
                      absences: item.numero_faltas,
                      attendance: item.percentual_carga_horaria_frequentada,
                      average: item.media_final_disciplina?.text ?? item.media_disciplina?.text,
                      status: item.situacao)
            },
            assessments: assessments.enumerated().compactMap { index, item in
                guard let date = item.data.flatMap(Self.date) else { return nil }
                let title = [item.descricao, item.tipo, item.sigla].compactMap { $0 }.first { !$0.isEmpty }
                return Assessment(id: item.id.map(String.init) ?? "n\(index)", title: title ?? "Avaliação",
                                  course: CourseName.clean(item.diario ?? ""), date: date)
            },
            history: history)
    }

    /// Seven months covers the longest grid. Returns nil on failure, because the rest of the data is still good.
    private func history(now: Date) async throws -> [DayRecord]? {
        let calendar = Calendar(identifier: .gregorian)
        var lessons: [Int: LessonDTO] = [:]
        for back in 0..<7 {
            let month = calendar.dateComponents([.year, .month], from: calendar.date(byAdding: .month, value: -back, to: now)!)
            do {
                let page: [LessonDTO] = try await list("api/ensino/minhas-aulas/\(month.year!)/\(month.month!)/")
                for lesson in page { lessons[lesson.id] = lesson }
            } catch SUAPError.http(404) {
                continue  // No classes that month.
            } catch SUAPError.sessionExpired {
                throw SUAPError.sessionExpired
            } catch {
                return nil
            }
        }
        var days: [Date: DayRecord] = [:]
        for lesson in lessons.values {
            guard let date = Self.date(lesson.data) else { return nil }
            var day = days[date] ?? DayRecord(date: date, classes: 0, absences: 0)
            day.classes += lesson.qtd_aulas
            day.absences += lesson.faltas
            days[date] = day
        }
        return days.values.sorted { $0.date < $1.date }
    }

    // MARK: Requests

    private func termDates(_ period: PeriodDTO) async -> (start: Date?, end: Date?)? {
        // Optional: some accounts may not have a calendar, and widgets work without it.
        guard let dto: CalendarDTO = try? await get(url("api/ensino/meu-calendario-academico/\(period.ano_letivo)/\(period.periodo_letivo)/"))
        else { return nil }
        return (dto.data_inicio.flatMap(Self.date), dto.data_fim.flatMap(Self.date))
    }

    private func list<T: Decodable & Sendable>(_ path: String) async throws -> [T] {
        var all: [T] = []
        var next: URL? = url(path)
        var visited: Set<URL> = []
        while let current = next, visited.insert(current).inserted, visited.count <= 20 {
            let page: Page<T> = try await get(current)
            all += page.results
            next = page.next.flatMap { URL(string: $0, relativeTo: current) }.flatMap(sameOrigin)
        }
        return all
    }

    private func url(_ path: String) -> URL { tokens.base.appending(path: path) }

    /// The bearer token must never leave the configured server, or travel over plain HTTP.
    private func sameOrigin(_ url: URL) -> URL? {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: true),
              parts.host == tokens.base.host() else { return nil }
        parts.scheme = "https"
        parts.port = tokens.base.port
        return parts.url
    }

    private func get<T: Decodable>(_ url: URL) async throws -> T {
        var (data, status) = try await send(url)
        if status == 401 {
            try await renew()
            (data, status) = try await send(url)
            if status == 401 { throw SUAPError.sessionExpired }
        }
        return try Self.decode(data, status)
    }

    private func send(_ url: URL) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.setValue("Bearer \(tokens.access)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return try await Self.perform(request)
    }

    private func renew() async throws {
        struct Renewed: Decodable { var access: String?; var refresh: String? }
        let (data, status) = try await Self.post(url("api/token/refresh"), ["refresh": tokens.refresh])
        if status == 400 || status == 401 || status == 403 { throw SUAPError.sessionExpired }
        let renewed: Renewed = try Self.decode(data, status)
        guard let access = renewed.access else { throw SUAPError.sessionExpired }
        tokens.access = access
        tokens.refresh = renewed.refresh ?? tokens.refresh
        onRotate(tokens)
    }

    private static func post(_ url: URL, _ body: [String: String]) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = try JSONEncoder().encode(body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        return try await perform(request)
    }

    private static func perform(_ request: URLRequest) async throws -> (Data, Int) {
        let (data, response) = try await session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    private static func decode<T: Decodable>(_ data: Data, _ status: Int) throws -> T {
        guard (200..<300).contains(status) else { throw SUAPError.http(status) }
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw SUAPError.unexpectedResponse }
    }

    /// SUAP documents dates as plain strings, so accept both ISO and Brazilian order.
    static func date(_ text: String) -> Date? {
        for format in ["yyyy-MM-dd", "dd/MM/yyyy"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = format
            if let date = formatter.date(from: String(text.prefix(10))) { return date }
        }
        return nil
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

// MARK: - Response shapes (field names are SUAP's)

private struct Page<T: Decodable & Sendable>: Decodable, Sendable {
    var results: [T]
    var next: String?
}

private struct PeriodDTO: Decodable, Sendable { var ano_letivo: Int; var periodo_letivo: Int }
private struct CalendarDTO: Decodable, Sendable { var data_inicio: String?; var data_fim: String? }

private struct ClassDTO: Decodable, Sendable {
    var id: Loose?
    var sigla: String?
    var descricao: String?
    var locais_de_aula: [String]?
    var horarios_de_aula: String?
}

private struct ReportDTO: Decodable, Sendable {
    var codigo_diario: Loose?
    var disciplina: String?
    var numero_faltas: Int?
    var percentual_carga_horaria_frequentada: Double?
    var situacao: String?
    var media_disciplina: Loose?
    var media_final_disciplina: Loose?
}

private struct LessonDTO: Decodable, Sendable {
    var id: Int
    var data: String
    var qtd_aulas: Int
    var faltas: Int
}

private struct AssessmentDTO: Decodable, Sendable {
    var id: Int?
    var tipo: String?
    var sigla: String?
    var descricao: String?
    var data: String?
    var diario: String?
}

/// SUAP returns some values as either a string or a number.
private struct Loose: Decodable, Sendable {
    var text: String?
    init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer()
        if let string = try? box.decode(String.self) { text = string.isEmpty ? nil : string }
        else if let int = try? box.decode(Int.self) { text = String(int) }
        else if let double = try? box.decode(Double.self) { text = String(double) }
    }
}
