import ServiceManagement
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("Geral", systemImage: "gearshape") { GeneralSettings() }
            Tab("Horários", systemImage: "clock") { BellSettings() }
        }
        .frame(width: 460, height: 520)
    }
}

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Abrir ao iniciar sessão", isOn: $opensAtLogin)
                    .onChange(of: opensAtLogin) { _, enabled in setLogin(enabled) }
            } footer: {
                Text(loginError ?? "Com o app aberto, os dados são atualizados a cada 3 horas.").foregroundStyle(.secondary)
            }
            if model.isSignedIn {
                Section("Conta") {
                    if let snapshot = model.snapshot {
                        LabeledContent("Período", value: snapshot.period)
                        LabeledContent("Última atualização", value: snapshot.updatedAt.formatted(date: .abbreviated, time: .shortened))
                    }
                    Button("Sair do SUAP", role: .destructive) { model.signOut() }
                }
            }
        }
        .formStyle(.grouped)
    }

    private func setLogin(_ enabled: Bool) {
        guard enabled != (SMAppService.mainApp.status == .enabled) else { return }
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            opensAtLogin = !enabled
        }
    }
}

private struct BellSettings: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Form {
            ForEach([("M", "Manhã"), ("V", "Tarde"), ("N", "Noite")], id: \.0) { shift, title in
                Section(title) {
                    ForEach(Array((model.bells.shifts[shift] ?? []).indices), id: \.self) { index in
                        HStack {
                            Text("\(shift)\(index + 1)").monospaced()
                            Spacer()
                            DatePicker("Início", selection: time(shift, index, \.start), displayedComponents: .hourAndMinute)
                            Text("até")
                            DatePicker("Fim", selection: time(shift, index, \.end), displayedComponents: .hourAndMinute)
                        }
                        .labelsHidden()
                    }
                }
            }
            Section {
                Button("Restaurar horários padrão") { model.bells = .ifrn }
            } footer: {
                Text("Os horários mudam de um campus para outro.").foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func time(_ shift: String, _ index: Int, _ key: WritableKeyPath<BellTable.Slot, Int> & Sendable) -> Binding<Date> {
        Binding {
            let minutes = model.bells.shifts[shift]?[index][keyPath: key] ?? 0
            return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
        } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            model.bells.shifts[shift]?[index][keyPath: key] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        }
    }
}
