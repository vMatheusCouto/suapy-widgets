import SwiftUI

struct ContentView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.isSignedIn {
            TimetableView()
        } else {
            SignInView()
        }
    }
}

struct SignInView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("server") private var server = "https://suap.ifrn.edu.br"
    @State private var user = ""
    @State private var password = ""

    var body: some View {
        Form {
            Section {
                TextField("Matrícula", text: $user).textContentType(.username)
                SecureField("Senha", text: $password).textContentType(.password)
                TextField("Servidor", text: $server)
            } header: {
                Text("Entrar no SUAP").font(.title2.bold())
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if let message = model.errorMessage {
                        Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                    Text("A senha vai direto para o SUAP e não é guardada. A sessão fica nas Chaves do macOS.")
                        .foregroundStyle(.secondary)
                }
                .font(.callout)
            }
            HStack {
                Spacer()
                if model.isBusy { ProgressView().controlSize(.small) }
                Button("Entrar", action: submit)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.isBusy || user.isEmpty || password.isEmpty)
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: 480)
        .frame(minWidth: 480, minHeight: 360)
    }

    private func submit() {
        Task {
            await model.signIn(server: server, user: user.trimmingCharacters(in: .whitespaces), password: password)
            if model.isSignedIn { password = "" }
        }
    }
}

struct TimetableView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let message = model.errorMessage {
                Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            if let schedule = model.schedule {
                if !schedule.unresolved.isEmpty {
                    Label("Sem horário definido para: \(schedule.unresolved.map { "\($0.name) (\($0.scheduleCode))" }.joined(separator: ", ")). Confira em Ajustes.",
                          systemImage: "clock.badge.exclamationmark")
                        .foregroundStyle(.orange)
                }
                TimelineView(.everyMinute) { context in
                    WeekView(schedule: schedule, now: context.date, showsRooms: true)
                }
                Text("Para adicionar os widgets, clique com o botão direito na mesa, escolha Editar Widgets e procure por Aulas.")
                    .font(.callout).foregroundStyle(.secondary)
            } else if model.isBusy {
                ProgressView("Buscando suas aulas…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                MessageView(symbol: "calendar", title: "Nada por aqui ainda")
            }
        }
        .padding()
        .frame(minWidth: 560, minHeight: 420)
        .navigationTitle("Aulas")
        .navigationSubtitle(model.snapshot?.period ?? "")
        .toolbar {
            ToolbarItem {
                Button { Task { await model.refresh() } } label: {
                    if model.isBusy { ProgressView().controlSize(.small) } else { Label("Atualizar", systemImage: "arrow.clockwise") }
                }
                .disabled(model.isBusy)
            }
            ToolbarItem { SettingsLink { Label("Ajustes", systemImage: "gearshape") } }
        }
    }
}
