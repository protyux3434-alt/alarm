import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

struct AlarmEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @State var alarm: AlarmItem
    var onSave: (AlarmItem) -> Void

    @State private var time: Date
    @State private var songs: [String] = Dirs.songFiles()
    @State private var searching = false
    @State private var importing = false

    init(alarm: AlarmItem, onSave: @escaping (AlarmItem) -> Void) {
        _alarm = State(initialValue: alarm)
        self.onSave = onSave
        var c = DateComponents()
        c.hour = alarm.hour; c.minute = alarm.minute
        _time = State(initialValue: Calendar.current.date(from: c) ?? Date())
        // La canción guardada debe estar en el Picker aunque el archivo ya
        // no esté en Songs, o la selección quedaría en blanco.
        var list = Dirs.songFiles()
        if !list.contains(alarm.songFile) { list.append(alarm.songFile) }
        _songs = State(initialValue: list)
    }

    private func dayLetter(_ day: Int) -> String {
        // 1=domingo … 7=sábado
        ["D", "L", "M", "X", "J", "V", "S"][day - 1]
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Hora") {
                    DatePicker("Hora", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel).labelsHidden()
                    TextField("Nombre (opcional)", text: $alarm.label)
                }
                Section("Se repite") {
                    HStack {
                        ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in
                            Button(dayLetter(day)) {
                                alarm.repeatMask ^= (1 << day)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(alarm.repeatMask & (1 << day) != 0 ? .red : .gray.opacity(0.35))
                        }
                    }
                    Text(alarm.repeatText).font(.footnote).foregroundStyle(.secondary)
                }
                Section("Posponer") {
                    Picker("Minutos", selection: $alarm.snoozeMinutes) {
                        Text("5 min").tag(5)
                        Text("9 min").tag(9)
                        Text("15 min").tag(15)
                    }.pickerStyle(.segmented)
                }
                Section("Canción") {
                    Picker("Canción", selection: $alarm.songFile) {
                        ForEach(songs, id: \.self) { file in
                            Text((file as NSString).deletingPathExtension).tag(file)
                        }
                    }
                    Button { searching = true } label: {
                        Label("Buscar canción en internet", systemImage: "magnifyingglass")
                    }
                    Button { importing = true } label: {
                        Label("Importar MP3 desde Archivos", systemImage: "folder")
                    }
                    HStack {
                        Text("Empieza en el segundo")
                        Spacer()
                        Stepper("\(Int(alarm.startOffset)) s", value: $alarm.startOffset,
                                in: 0...120, step: 1)
                            .fixedSize()
                    }
                    Text("La alarma del sistema repite en bucle un recorte de 29 s de tu canción desde ese segundo.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Alarma")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        let c = Calendar.current.dateComponents([.hour, .minute], from: time)
                        alarm.hour = c.hour ?? alarm.hour
                        alarm.minute = c.minute ?? alarm.minute
                        alarm.enabled = true
                        onSave(alarm)
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $searching) {
                SongSearchView { file in
                    songs = Dirs.songFiles()
                    alarm.songFile = file
                    alarm.startOffset = 0
                }
            }
            .fileImporter(isPresented: $importing,
                          allowedContentTypes: [.audio],
                          allowsMultipleSelection: false) { result in
                guard case .success(let urls) = result, let url = urls.first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let dest = Dirs.songs.appendingPathComponent(url.lastPathComponent)
                try? FileManager.default.removeItem(at: dest)
                if (try? FileManager.default.copyItem(at: url, to: dest)) != nil {
                    songs = Dirs.songFiles()
                    alarm.songFile = url.lastPathComponent
                    alarm.startOffset = 0
                }
            }
        }
    }
}

struct SongResult: Identifiable {
    var id = UUID()
    var title: String
    var artist: String
    var album: String
    var preview: String
    var artwork: String
}

struct SongSearchView: View {
    @Environment(\.dismiss) private var dismiss
    var onPick: (String) -> Void
    @State private var query = ""
    @State private var results: [SongResult] = []
    @State private var status = "Busca por canción, artista o álbum. Se guarda el trozo oficial de 30 segundos (el estribillo) y la alarma lo repite en bucle."
    @State private var player: AVPlayer?
    @State private var playingID: UUID?
    @State private var downloading = false

    var body: some View {
        NavigationStack {
            List {
                Text(status).font(.footnote).foregroundStyle(.secondary)
                ForEach(results) { r in
                    HStack(spacing: 12) {
                        AsyncImage(url: URL(string: r.artwork)) { img in
                            img.resizable().scaledToFill()
                        } placeholder: { Color.gray.opacity(0.3) }
                        .frame(width: 48, height: 48).clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading) {
                            Text(r.title).font(.headline).lineLimit(1)
                            Text("\(r.artist) · \(r.album)").font(.footnote)
                                .foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Button {
                            togglePreview(r)
                        } label: {
                            Image(systemName: playingID == r.id ? "pause.circle.fill" : "play.circle.fill")
                                .font(.title2).foregroundStyle(.red)
                        }.buttonStyle(.plain)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { Task { await download(r) } }
                }
            }
            .navigationTitle("Buscar canción")
            .searchable(text: $query, prompt: "Canción, artista o álbum…")
            .onSubmit(of: .search) { Task { await search() } }
            .toolbar {
                Button("Cerrar") { player?.pause(); dismiss() }
            }
            .overlay { if downloading { ProgressView("Guardando…") } }
            .task { await trending() }
        }
    }

    private func togglePreview(_ r: SongResult) {
        if playingID == r.id {
            player?.pause(); playingID = nil
        } else if let url = URL(string: r.preview) {
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            try? AVAudioSession.sharedInstance().setActive(true)
            player = AVPlayer(url: url)
            player?.play()
            playingID = r.id
        }
    }

    private func fetchJSON(_ urlString: String) async -> Any? {
        guard let url = URL(string: urlString),
              let (data, _) = try? await URLSession.shared.data(from: url) else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    private func parseItunes(_ json: Any?) -> [SongResult] {
        guard let dict = json as? [String: Any],
              let arr = dict["results"] as? [[String: Any]] else { return [] }
        return arr.compactMap { r in
            guard let preview = r["previewUrl"] as? String else { return nil }
            let art = (r["artworkUrl100"] as? String ?? "")
                .replacingOccurrences(of: "100x100", with: "200x200")
            return SongResult(title: r["trackName"] as? String ?? "",
                              artist: r["artistName"] as? String ?? "",
                              album: r["collectionName"] as? String ?? "",
                              preview: preview, artwork: art)
        }
    }

    private func parseDeezer(_ json: Any?) -> [SongResult] {
        guard let dict = json as? [String: Any],
              let arr = dict["data"] as? [[String: Any]] else { return [] }
        return arr.compactMap { t in
            guard let preview = t["preview"] as? String, !preview.isEmpty else { return nil }
            let artist = (t["artist"] as? [String: Any])?["name"] as? String ?? ""
            let album = t["album"] as? [String: Any]
            return SongResult(title: t["title"] as? String ?? "", artist: artist,
                              album: album?["title"] as? String ?? "",
                              preview: preview,
                              artwork: album?["cover_medium"] as? String ?? "")
        }
    }

    private func trending() async {
        let json = await fetchJSON("https://api.deezer.com/chart/0/tracks?limit=25")
        let found = parseDeezer(json)
        if !found.isEmpty {
            results = found
            status = "Populares ahora mismo. Toca una para usarla en tu alarma (▶ para escucharla)."
        }
    }

    private func search() async {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return }
        status = "Buscando «\(q)»…"
        let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q
        async let itunes = fetchJSON(
            "https://itunes.apple.com/search?term=\(enc)&media=music&entity=song&limit=25&country=ES")
        async let deezer = fetchJSON("https://api.deezer.com/search?q=\(enc)&limit=25")
        var merged: [SongResult] = []
        var seen = Set<String>()
        for r in parseItunes(await itunes) + parseDeezer(await deezer) {
            let key = "\(r.title.lowercased())|\(r.artist.lowercased())"
            if seen.insert(key).inserted { merged.append(r) }
        }
        results = merged
        status = merged.isEmpty
            ? "Sin resultados con audio. Prueba otro nombre o importa tu MP3."
            : "Toca una canción para usarla en tu alarma (▶ para escucharla antes)."
    }

    private func download(_ r: SongResult) async {
        guard let url = URL(string: r.preview) else { return }
        downloading = true
        defer { downloading = false }
        player?.pause(); playingID = nil
        guard let (data, _) = try? await URLSession.shared.data(from: url) else {
            status = "No se pudo descargar. Revisa la conexión."
            return
        }
        let ext = url.pathExtension.isEmpty ? "m4a" : url.pathExtension
        let safe = "\(r.artist) - \(r.title)"
            .components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>"))
            .joined(separator: "-")
        let file = "\(safe).\(ext)"
        do {
            try data.write(to: Dirs.songs.appendingPathComponent(file))
            onPick(file)
            dismiss()
        } catch {
            status = "No se pudo guardar la canción."
        }
    }
}
