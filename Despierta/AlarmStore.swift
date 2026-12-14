import ActivityKit
import AlarmKit
import AVFoundation
import Foundation
import SwiftUI

@MainActor
@Observable
final class AlarmStore {
    var alarms: [AlarmItem] = []
    var authorization: AlarmManager.AuthorizationState = AlarmManager.shared.authorizationState
    var statusMessage: String = ""
    var systemAlarmCount: Int = 0

    init() {
        load()
        ensureBuiltinTone()
        Task { await observe() }
        Task { await rescheduleAll() }
    }

    // MARK: Persistencia (compatible con la app anterior)
    func load() {
        let saved = UserDefaults.standard.array(forKey: "alarms_v1") as? [[String: Any]] ?? []
        alarms = saved.compactMap(AlarmItem.init(dict:))
        // Si se apagó desde la pantalla de bloqueo una alarma de una sola
        // vez, reflejarlo aquí.
        if let stopped = UserDefaults.standard.string(forKey: "alarmkit_stopped_id") {
            UserDefaults.standard.removeObject(forKey: "alarmkit_stopped_id")
            if let i = alarms.firstIndex(where: { $0.id == stopped }), alarms[i].repeatMask == 0 {
                alarms[i].enabled = false
                save()
            }
        }
    }
    func save() {
        UserDefaults.standard.set(alarms.map(\.dict), forKey: "alarms_v1")
    }

    // MARK: Autorización AlarmKit
    func requestAuthorization() async {
        do {
            authorization = try await AlarmManager.shared.requestAuthorization()
            if authorization == .authorized { await rescheduleAll() }
        } catch {
            statusMessage = "No se pudo pedir el permiso de alarmas: \(error.localizedDescription)"
        }
    }

    private func observe() async {
        for await state in AlarmManager.shared.authorizationUpdates {
            authorization = state
        }
    }
    func observeAlarms() async {
        for await list in AlarmManager.shared.alarmUpdates {
            systemAlarmCount = list.count
        }
    }

    // MARK: Programación AlarmKit
    func rescheduleAll() async {
        guard authorization == .authorized else { return }
        // Solo programar las que el sistema no tiene ya: reprogramar una
        // existente podría pisar una posposición en curso al abrir la app.
        let existing = Set(((try? AlarmManager.shared.alarms) ?? []).map(\.id))
        for alarm in alarms where alarm.enabled && !existing.contains(alarm.uuid) {
            await schedule(alarm)
        }
    }

    func upsert(_ alarm: AlarmItem) async {
        if let i = alarms.firstIndex(where: { $0.id == alarm.id }) {
            alarms[i] = alarm
        } else {
            alarms.append(alarm)
        }
        save()
        cancel(alarm)
        if alarm.enabled { await schedule(alarm) }
    }

    func setEnabled(_ alarm: AlarmItem, _ on: Bool) async {
        guard let i = alarms.firstIndex(where: { $0.id == alarm.id }) else { return }
        alarms[i].enabled = on
        save()
        if on { await schedule(alarms[i]) } else { cancel(alarms[i]) }
    }

    func delete(_ alarm: AlarmItem) {
        cancel(alarm)
        alarms.removeAll { $0.id == alarm.id }
        save()
    }

    func cancel(_ alarm: AlarmItem) {
        try? AlarmManager.shared.stop(id: alarm.uuid)
        try? AlarmManager.shared.cancel(id: alarm.uuid)
    }

    private func presentation(for alarm: AlarmItem) -> AlarmPresentation {
        let title: LocalizedStringResource =
            alarm.label.isEmpty ? "¡A despertarse!" : LocalizedStringResource(stringLiteral: alarm.label)
        let alert = AlarmPresentation.Alert(
            title: title,
            stopButton: AlarmButton(text: "Apagar", textColor: .white,
                                    systemImageName: "alarm.waves.left.and.right.fill"),
            secondaryButton: AlarmButton(
                text: LocalizedStringResource(stringLiteral: "Posponer \(alarm.snoozeMinutes) min"),
                textColor: .white, systemImageName: "zzz"),
            secondaryButtonBehavior: .countdown)
        let countdown = AlarmPresentation.Countdown(
            title: title,
            pauseButton: AlarmButton(text: "Pausar", textColor: .orange,
                                     systemImageName: "pause.fill"))
        let paused = AlarmPresentation.Paused(
            title: title,
            resumeButton: AlarmButton(text: "Seguir", textColor: .green,
                                      systemImageName: "play.fill"))
        return AlarmPresentation(alert: alert, countdown: countdown, paused: paused)
    }

    func schedule(_ alarm: AlarmItem) async {
        guard authorization == .authorized else {
            statusMessage = "Falta el permiso de alarmas del sistema."
            return
        }
        let soundName = await exportClip(for: alarm)
        let attributes = AlarmAttributes<DespiertaMetadata>(
            presentation: presentation(for: alarm),
            metadata: DespiertaMetadata(alarmID: alarm.id,
                                        label: alarm.label.isEmpty ? "¡A despertarse!" : alarm.label,
                                        songName: alarm.songName),
            tintColor: .red)
        let time = Alarm.Schedule.Relative.Time(hour: alarm.hour, minute: alarm.minute)
        let schedule: Alarm.Schedule
        if alarm.weekdays.isEmpty {
            schedule = .relative(.init(time: time, repeats: .never))
        } else {
            let days: [Locale.Weekday] = alarm.weekdays.compactMap { d -> Locale.Weekday? in
                switch d {
                case 1: return .sunday
                case 2: return .monday
                case 3: return .tuesday
                case 4: return .wednesday
                case 5: return .thursday
                case 6: return .friday
                case 7: return .saturday
                default: return nil
                }
            }
            schedule = .relative(.init(time: time, repeats: .weekly(days)))
        }
        let configuration = AlarmManager.AlarmConfiguration<DespiertaMetadata>(
            countdownDuration: Alarm.CountdownDuration(
                preAlert: nil, postAlert: TimeInterval(alarm.snoozeMinutes * 60)),
            schedule: schedule,
            attributes: attributes,
            stopIntent: StopDespiertaIntent(alarmID: alarm.uuid),
            secondaryIntent: nil,
            sound: soundName.map { .named($0) } ?? .default)
        do {
            _ = try await AlarmManager.shared.schedule(id: alarm.uuid, configuration: configuration)
            statusMessage = "Alarma de las \(alarm.timeText) programada en el sistema ✓"
        } catch {
            statusMessage = "El sistema no aceptó la alarma: \(error.localizedDescription)"
        }
    }

    /// Prueba real de pantalla de bloqueo: alarma del sistema en 10 segundos,
    /// con Posponer de 1 minuto. Bloquea el iPhone y espera.
    func testIn10Seconds() async {
        guard authorization == .authorized else {
            await requestAuthorization()
            guard authorization == .authorized else { return }
        }
        var probe = alarms.first ?? AlarmItem(hour: 7, minute: 0, label: "Prueba")
        probe.label = "Prueba de Despierta"
        probe.snoozeMinutes = 1
        // Un único id para la alarma de prueba: el mismo en el schedule, en
        // los metadatos (botones de la Live Activity) y en el intent Apagar.
        // Antes cada uno llevaba un id distinto y Apagar/Pausar no la encontraban.
        let testID = UUID()
        let soundName = await exportClip(for: probe)
        let attributes = AlarmAttributes<DespiertaMetadata>(
            presentation: presentation(for: probe),
            metadata: DespiertaMetadata(alarmID: testID.uuidString, label: "Prueba de Despierta",
                                        songName: probe.songName),
            tintColor: .red)
        let configuration = AlarmManager.AlarmConfiguration<DespiertaMetadata>(
            countdownDuration: Alarm.CountdownDuration(preAlert: 10, postAlert: 60),
            schedule: nil,
            attributes: attributes,
            stopIntent: StopDespiertaIntent(alarmID: testID),
            secondaryIntent: nil,
            sound: soundName.map { .named($0) } ?? .default)
        do {
            _ = try await AlarmManager.shared.schedule(id: testID, configuration: configuration)
            statusMessage = "Prueba en 10 s: bloquea el iPhone ahora."
        } catch {
            statusMessage = "No se pudo programar la prueba: \(error.localizedDescription)"
        }
    }

    // MARK: Sonido (recorte de 29 s en Library/Sounds, en bucle por el sistema)
    func exportClip(for alarm: AlarmItem) async -> String? {
        let src = Dirs.songs.appendingPathComponent(alarm.songFile)
        guard FileManager.default.fileExists(atPath: src.path) else { return nil }
        // El nombre incluye canción (hash estable) y tamaño: si cambias la
        // canción de la alarma, no se reutiliza el recorte de la anterior.
        var size = 0
        if let attrs = try? FileManager.default.attributesOfItem(atPath: src.path),
           let number = attrs[.size] as? NSNumber {
            size = number.intValue
        }
        var hash: UInt64 = 1469598103934665603
        for byte in alarm.songFile.utf8 {
            hash = (hash ^ UInt64(byte)) &* 1099511628211
        }
        let name = "\(alarm.id)_\(Int(alarm.startOffset))_\(String(hash, radix: 16))_\(size).m4a"
        let out = Dirs.sounds.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: out.path) { return name }
        let asset = AVURLAsset(url: src)
        guard let export = AVAssetExportSession(asset: asset,
                                                presetName: AVAssetExportPresetAppleM4A) else { return nil }
        let duration = (try? await asset.load(.duration).seconds) ?? 0
        guard duration > 0 else { return nil }
        var start = alarm.startOffset
        if start < 0 || start > duration - 1 { start = 0 }
        let len = min(29.0, duration - start)
        // Exportar a un temporal y mover al final: un recorte a medias nunca
        // queda cacheado como si estuviera completo.
        let tmp = Dirs.sounds.appendingPathComponent(name + ".tmp.m4a")
        try? FileManager.default.removeItem(at: tmp)
        export.outputURL = tmp
        export.outputFileType = .m4a
        export.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                       duration: CMTime(seconds: len, preferredTimescale: 600))
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            export.exportAsynchronously { cont.resume() }
        }
        guard export.status == .completed else {
            try? FileManager.default.removeItem(at: tmp)
            return nil
        }
        try? FileManager.default.removeItem(at: out)
        do {
            try FileManager.default.moveItem(at: tmp, to: out)
            return name
        } catch {
            try? FileManager.default.removeItem(at: tmp)
            return nil
        }
    }

    private func ensureBuiltinTone() {
        let path = Dirs.songs.appendingPathComponent("Tono de la app.wav")
        guard !FileManager.default.fileExists(atPath: path.path) else { return }
        let sr = 44100, secs = 8.0
        let frames = Int(Double(sr) * secs)
        var data = Data(count: 44 + frames * 2)
        data.withUnsafeMutableBytes { raw in
            let b = raw.baseAddress!.assumingMemoryBound(to: UInt8.self)
            func put(_ s: String, _ off: Int) { for (i, c) in s.utf8.enumerated() { b[off + i] = c } }
            func u32(_ v: UInt32, _ off: Int) { withUnsafeBytes(of: v.littleEndian) { b[off] = $0[0]; b[off+1] = $0[1]; b[off+2] = $0[2]; b[off+3] = $0[3] } }
            func u16(_ v: UInt16, _ off: Int) { withUnsafeBytes(of: v.littleEndian) { b[off] = $0[0]; b[off+1] = $0[1] } }
            put("RIFF", 0); u32(UInt32(36 + frames * 2), 4); put("WAVEfmt ", 8)
            u32(16, 16); u16(1, 20); u16(1, 22); u32(UInt32(sr), 24); u32(UInt32(sr * 2), 28)
            u16(2, 32); u16(16, 34); put("data", 36); u32(UInt32(frames * 2), 40)
            let notes = [659.25, 783.99, 1046.50, 783.99, 880.00, 1046.50, 1318.51, 1046.50]
            for i in 0..<frames {
                let t = Double(i) / Double(sr)
                let idx = Int(t * 2) % 8
                let local = t - floor(t * 2) / 2.0
                let env = min(1.0, local * 30) * exp(-local * 3.0)
                let v = sin(2 * .pi * notes[idx] * t) * 0.7 + sin(2 * .pi * notes[idx] * 2 * t) * 0.2
                let sample = Int16(v * env * 28000)
                u16(UInt16(bitPattern: sample), 44 + i * 2)
            }
        }
        try? data.write(to: path)
    }
}
