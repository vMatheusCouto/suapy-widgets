import Observation
import SwiftUI
import WidgetKit

@MainActor @Observable
final class AppModel {
    private(set) var isSignedIn: Bool
    private(set) var snapshot: Snapshot?
    private(set) var isBusy = false
    var errorMessage: String?
    var bells: BellTable {
        didSet {
            guard bells != oldValue else { return }
            do { try Store.save(bells) } catch { errorMessage = error.localizedDescription }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    @ObservationIgnored private var client: SUAPClient?
    @ObservationIgnored private var refreshLoop: Task<Void, Never>?

    init() {
        bells = Store.loadBells()
        let tokens = Keychain.load()
        isSignedIn = tokens != nil
        snapshot = tokens == nil ? nil : Store.loadSnapshot()
        client = tokens.map(Self.makeClient)
        refreshLoop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(3 * 3600))
            }
        }
    }

    var schedule: Schedule? { snapshot.map { Schedule(snapshot: $0, bells: bells) } }

    func signIn(server: String, user: String, password: String) async {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = nil
        do {
            let tokens = try await SUAPClient.login(server: server, user: user, password: password)
            if !Keychain.save(tokens) { errorMessage = "Não foi possível salvar a sessão nas Chaves. Você precisará entrar de novo na próxima vez." }
            client = Self.makeClient(tokens)
            isSignedIn = true
        } catch {
            errorMessage = error.localizedDescription
        }
        isBusy = false
        if isSignedIn { await refresh() }
    }

    func refresh() async {
        guard let client, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            var fresh = try await client.fetchSnapshot()
            // Signing out during the request must win.
            guard self.client === client else { return }
            let historyFailed = fresh.history == nil
            if historyFailed { fresh.history = snapshot?.history }
            try Store.save(fresh)
            snapshot = fresh
            errorMessage = historyFailed ? "Não foi possível buscar o histórico de aulas." : nil
            WidgetCenter.shared.reloadAllTimelines()
        } catch SUAPError.sessionExpired {
            guard self.client === client else { return }
            // Keep the timetable on screen; only the session is gone.
            Keychain.delete()
            self.client = nil
            isSignedIn = false
            errorMessage = SUAPError.sessionExpired.localizedDescription
        } catch {
            guard self.client === client else { return }
            errorMessage = error.localizedDescription
        }
    }

    func signOut() {
        client = nil
        Keychain.delete()
        Store.deleteSnapshot()
        snapshot = nil
        isSignedIn = false
        errorMessage = nil
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func makeClient(_ tokens: Tokens) -> SUAPClient {
        SUAPClient(tokens: tokens) { rotated in
            // A sign-out may have removed the item; do not bring it back.
            if Keychain.load() != nil { Keychain.save(rotated) }
        }
    }
}
