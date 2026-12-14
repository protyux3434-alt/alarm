import AlarmKit
import AppIntents
import Foundation

/// Botón «Apagar» de la alarma del sistema y de la Live Activity.
struct StopDespiertaIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Apagar alarma"
    @Parameter(title: "Alarm ID") var alarmID: String
    init() { alarmID = "" }
    init(alarmID: UUID) { self.alarmID = alarmID.uuidString }
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) {
            try? AlarmManager.shared.stop(id: id)
            // Marca para que la app, al abrirse, apague la alarma si era de
            // una sola vez (mismo contenedor: UserDefaults estándar).
            UserDefaults.standard.set(id.uuidString, forKey: "alarmkit_stopped_id")
        }
        return .result()
    }
}

/// Pausar la cuenta atrás de una posposición desde la Live Activity.
struct PauseDespiertaIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Pausar posposición"
    @Parameter(title: "Alarm ID") var alarmID: String
    init() { alarmID = "" }
    init(alarmID: UUID) { self.alarmID = alarmID.uuidString }
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) {
            try? AlarmManager.shared.pause(id: id)
        }
        return .result()
    }
}

/// Reanudar la cuenta atrás de una posposición desde la Live Activity.
struct ResumeDespiertaIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Seguir posposición"
    @Parameter(title: "Alarm ID") var alarmID: String
    init() { alarmID = "" }
    init(alarmID: UUID) { self.alarmID = alarmID.uuidString }
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) {
            try? AlarmManager.shared.resume(id: id)
        }
        return .result()
    }
}
