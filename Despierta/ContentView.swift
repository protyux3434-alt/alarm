import AlarmKit
import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(AlarmStore.self) private var store
    @State private var editing: AlarmItem?
    @State private var creating = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Alarmas del sistema con tu canción 🎵")
                            .font(.headline)
                        Text("Suenan en la pantalla de bloqueo con botones Apagar y Posponer, aunque el iPhone esté en silencio, en Concentración o la app esté cerrada.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        authRow
                        if !store.statusMessage.isEmpty {
                            Text(store.statusMessage).font(.footnote).foregroundStyle(.secondary)
                        }
                        Button {
                            Task { await store.testIn10Seconds() }
                        } label: {
                            Label("Probar en 10 s (bloquea el iPhone)", systemImage: "alarm")
                        }
                        .buttonStyle(.borderedProminent).tint(.red)
                    }
                    .padding(.vertical, 4)
                }
                Section("Tus alarmas") {
                    if store.alarms.isEmpty {
                        Text("Sin alarmas. Toca ＋ para crear la primera.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(store.alarms) { alarm in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(alarm.timeText)
                                    .font(.system(size: 38, weight: .light))
                                    .foregroundStyle(alarm.enabled ? .white : .secondary)
                                Text("\(alarm.label.isEmpty ? "" : alarm.label + " · ")\(alarm.repeatText) · ♪ \(alarm.songName) · posponer \(alarm.snoozeMinutes) min")
                                    .font(.footnote).foregroundStyle(.red)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { alarm.enabled },
                                set: { on in Task { await store.setEnabled(alarm, on) } }))
                                .labelsHidden().tint(.red)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { editing = alarm }
                    }
                    .onDelete { offsets in
                        // Capturar antes de borrar: delete() muta el array y
                        // los índices siguientes dejarían de ser válidos.
                        let toDelete = offsets.map { store.alarms[$0] }
                        for alarm in toDelete { store.delete(alarm) }
                    }
                }
            }
            .navigationTitle("Despierta")
            .toolbar {
                Button {
                    creating = true
                } label: { Image(systemName: "plus") }
            }
            .sheet(isPresented: $creating) {
                AlarmEditorView(alarm: newAlarm()) { saved in Task { await store.upsert(saved) } }
            }
            .sheet(item: $editing) { alarm in
                AlarmEditorView(alarm: alarm) { saved in Task { await store.upsert(saved) } }
            }
        }
    }

    @ViewBuilder private var authRow: some View {
        switch store.authorization {
        case .authorized:
            Label("Alarmas del sistema permitidas ✓ (\(store.systemAlarmCount) programadas)",
                  systemImage: "checkmark.circle.fill")
                .font(.footnote).foregroundStyle(.green)
        case .denied:
            VStack(alignment: .leading, spacing: 6) {
                Label("Permiso de alarmas denegado: sin él no suena nada.",
                      systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(.orange)
                Button("Abrir Ajustes") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }.font(.footnote)
            }
        default:
            Button("Permitir alarmas del sistema") {
                Task { await store.requestAuthorization() }
            }
            .buttonStyle(.borderedProminent).tint(.red)
        }
    }

    private func newAlarm() -> AlarmItem {
        let in8h = Date().addingTimeInterval(8 * 3600)
        let c = Calendar.current.dateComponents([.hour, .minute], from: in8h)
        return AlarmItem(hour: c.hour ?? 7, minute: c.minute ?? 0,
                         songFile: Dirs.songFiles().first ?? "Tono de la app.wav")
    }
}
