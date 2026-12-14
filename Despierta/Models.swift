import Foundation

/// Misma forma que guardaba la app Objective-C en `alarms_v1`, para que al
/// instalar esta versión encima (mismo bundle) se conserven las alarmas.
struct AlarmItem: Identifiable, Equatable {
    var id: String
    var hour: Int
    var minute: Int
    var label: String
    var enabled: Bool
    /// Bit d (1=domingo … 7=sábado) = se repite ese día. 0 = una sola vez.
    var repeatMask: Int
    var snoozeMinutes: Int
    var songFile: String
    var startOffset: Double

    /// UUID estable para AlarmKit. Si el id guardado por la app anterior no
    /// tuviera formato UUID, se deriva uno determinista del propio id: con
    /// `UUID()` a secas cada acceso daría un valor distinto y programar /
    /// cancelar / apagar no encontrarían la misma alarma.
    var uuid: UUID {
        if let parsed = UUID(uuidString: id) { return parsed }
        var hash1: UInt64 = 1469598103934665603
        for byte in id.utf8 { hash1 = (hash1 ^ UInt64(byte)) &* 1099511628211 }
        var hash2: UInt64 = hash1 ^ 0x9e3779b97f4a7c15
        for byte in id.utf8.reversed() { hash2 = (hash2 ^ UInt64(byte)) &* 1099511628211 }
        let bytes = withUnsafeBytes(of: (hash1, hash2)) { Array($0) }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3],
                           bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11],
                           bytes[12], bytes[13], bytes[14], bytes[15]))
    }
    var timeText: String { String(format: "%02d:%02d", hour, minute) }
    var songName: String {
        (songFile as NSString).deletingPathExtension
    }
    var repeatText: String {
        if repeatMask == 0 { return "Una vez" }
        let all = (1...7).reduce(0) { $0 | (1 << $1) }
        if repeatMask == all { return "Todos los días" }
        let labor = (2...6).reduce(0) { $0 | (1 << $1) }
        if repeatMask == labor { return "Lunes a viernes" }
        let names = ["", "domingo", "lunes", "martes", "miércoles", "jueves", "viernes", "sábado"]
        var parts: [String] = []
        for d in 2...7 where repeatMask & (1 << d) != 0 { parts.append(names[d]) }
        if repeatMask & (1 << 1) != 0 { parts.append(names[1]) }
        return parts.joined(separator: ", ")
    }
    var weekdays: [Int] { (1...7).filter { repeatMask & (1 << $0) != 0 } }

    init(id: String = UUID().uuidString, hour: Int, minute: Int, label: String = "",
         enabled: Bool = true, repeatMask: Int = 0, snoozeMinutes: Int = 9,
         songFile: String = "Tono de la app.wav", startOffset: Double = 0) {
        self.id = id; self.hour = hour; self.minute = minute; self.label = label
        self.enabled = enabled; self.repeatMask = repeatMask
        self.snoozeMinutes = snoozeMinutes; self.songFile = songFile
        self.startOffset = startOffset
    }

    init?(dict: [String: Any]) {
        guard let id = dict["id"] as? String else { return nil }
        self.id = id
        self.hour = (dict["hour"] as? NSNumber)?.intValue ?? 7
        self.minute = (dict["minute"] as? NSNumber)?.intValue ?? 0
        self.label = dict["label"] as? String ?? ""
        self.enabled = (dict["enabled"] as? NSNumber)?.boolValue ?? true
        self.repeatMask = (dict["repeatMask"] as? NSNumber)?.intValue ?? 0
        self.snoozeMinutes = (dict["snoozeMinutes"] as? NSNumber)?.intValue ?? 9
        self.songFile = dict["songFile"] as? String ?? "Tono de la app.wav"
        self.startOffset = (dict["startOffset"] as? NSNumber)?.doubleValue ?? 0
    }

    var dict: [String: Any] {
        ["id": id, "hour": hour, "minute": minute, "label": label,
         "enabled": enabled, "repeatMask": repeatMask,
         "snoozeMinutes": snoozeMinutes, "songFile": songFile,
         "startOffset": startOffset]
    }
}

enum Dirs {
    static var songs: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Songs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    /// Library/Sounds: donde el sistema busca sonidos de alarma por nombre.
    static var sounds: URL {
        let lib = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        let dir = lib.appendingPathComponent("Sounds", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static func songFiles() -> [String] {
        let exts: Set<String> = ["mp3", "m4a", "aac", "wav", "aif", "aiff", "caf", "flac"]
        let all = (try? FileManager.default.contentsOfDirectory(atPath: songs.path)) ?? []
        return all.filter { exts.contains(($0 as NSString).pathExtension.lowercased()) }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }
}
