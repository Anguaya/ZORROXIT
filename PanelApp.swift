import SwiftUI
import CryptoKit

enum Juego: String, CaseIterable, Identifiable {
    case ff = "com.dts.freefireth"
    case ffmax = "com.dts.freefiremax"
    var id: String { rawValue }
    var titulo: String { self == .ff ? "Free Fire" : "Free Fire MAX" }
}

struct Parche: Identifiable, Hashable {
    let id: String
    let nombre: String
    let tipo: String
    let archivo: URL
}

final class Motor: ObservableObject {
    @Published var juego: Juego = .ff
    @Published var parches: [Parche] = []
    @Published var log: String = ""
    @Published var ocupado = false

    init() { cargar() }

    func cargar() {
        var lista: [Parche] = []
        if let items = try? FileManager.default.contentsOfDirectory(
            at: Bundle.main.bundleURL, includingPropertiesForKeys: nil) {
            for url in items {
                let n = url.lastPathComponent.lowercased()
                guard n.contains("holo") || n.contains("aim") else { continue }
                let tipo = n.contains("holo") ? "Holograma" : "Aimbot"
                lista.append(Parche(id: url.lastPathComponent,
                                    nombre: url.lastPathComponent,
                                    tipo: tipo, archivo: url))
            }
        }
        parches = lista.sorted { $0.tipo < $1.tipo }
    }

    func contenedor(_ bundleID: String) -> String? {
        guard let cls = NSClassFromString("MCMAppDataContainer") as? NSObject.Type else { return nil }
        let sel = NSSelectorFromString("containerWithIdentifier:error:")
        guard let obj = cls.perform(sel, with: bundleID, with: nil)?.takeUnretainedValue() else { return nil }
        return (obj as AnyObject).value(forKey: "containerPath") as? String
    }

    func estado(_ p: Parche) -> String {
        guard let base = contenedor(juego.rawValue) else { return "juego no encontrado" }
        let destino = URL(fileURLWithPath: base)
            .appendingPathComponent("Documents/regedit")
            .appendingPathComponent(p.archivo.lastPathComponent)
        guard let a = try? Data(contentsOf: p.archivo),
              let b = try? Data(contentsOf: destino) else { return "no instalado" }
        return SHA256.hash(data: a) == SHA256.hash(data: b) ? "instalado" : "no instalado"
    }

    func instalar(_ p: Parche) {
        ocupado = true
        DispatchQueue.global().async {
            var out = ""
            defer { DispatchQueue.main.async { self.log = out; self.ocupado = false } }
            guard let base = self.contenedor(self.juego.rawValue) else {
                out = "No se encontró \(self.juego.titulo). ¿Está instalado?"
                return
            }
            let docs = URL(fileURLWithPath: base).appendingPathComponent("Documents")
            let regedit = docs.appendingPathComponent("regedit")
            let backup = docs.appendingPathComponent("regedit_backup")
            do {
                try FileManager.default.createDirectory(at: regedit, withIntermediateDirectories: true)
                try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
                let destino = regedit.appendingPathComponent(p.archivo.lastPathComponent)
                if FileManager.default.fileExists(atPath: destino.path) {
                    let copia = backup.appendingPathComponent(p.archivo.lastPathComponent + ".orig")
                    if !FileManager.default.fileExists(atPath: copia.path) {
                        try FileManager.default.copyItem(at: destino, to: copia)
                    }
                }
                try? FileManager.default.removeItem(at: destino)
                try FileManager.default.copyItem(at: p.archivo, to: destino)
                try "1".write(to: destino.appendingPathExtension("nuevo"),
                              atomically: true, encoding: .utf8)
                out = "OK: \(p.archivo.lastPathComponent) instalado en \(self.juego.titulo).\nAbre el juego."
            } catch {
                out = "Error: \(error.localizedDescription)"
            }
        }
    }

    func quitar(_ p: Parche) {
        ocupado = true
        DispatchQueue.global().async {
            var out = ""
            defer { DispatchQueue.main.async { self.log = out; self.ocupado = false } }
            guard let base = self.contenedor(self.juego.rawValue) else {
                out = "No se encontró \(self.juego.titulo)."
                return
            }
            let docs = URL(fileURLWithPath: base).appendingPathComponent("Documents")
            let destino = docs.appendingPathComponent("regedit")
                .appendingPathComponent(p.archivo.lastPathComponent)
            let copia = docs.appendingPathComponent("regedit_backup")
                .appendingPathComponent(p.archivo.lastPathComponent + ".orig")
            try? FileManager.default.removeItem(at: destino)
            try? FileManager.default.removeItem(at: destino.appendingPathExtension("nuevo"))
            if FileManager.default.fileExists(atPath: copia.path) {
                try? FileManager.default.copyItem(at: copia, to: destino)
                out = "Restaurado original de \(p.archivo.lastPathComponent)"
            } else {
                out = "Parche quitado"
            }
        }
    }

    func cerrarJuego() {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
        p.arguments = ["FreeFire", "FreeFireMax"]
        try? p.run()
        log = "Juego cerrado"
    }
}

struct ContentView: View {
    @StateObject var m = Motor()
    var body: some View {
        NavigationStack {
            List {
                Section("Juego") {
                    Picker("Juego", selection: $m.juego) {
                        ForEach(Juego.allCases) { Text($0.titulo).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Parches") {
                    if m.parches.isEmpty { Text("No hay parches dentro de la app.") }
                    ForEach(m.parches) { p in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(p.tipo).font(.headline)
                            Text(p.nombre).font(.caption).foregroundStyle(.secondary)
                            HStack {
                                Button("Instalar") { m.instalar(p) }.buttonStyle(.borderedProminent)
                                Button("Quitar") { m.quitar(p) }.buttonStyle(.bordered)
                                Spacer()
                                Text(m.estado(p)).font(.caption2)
                            }
                        }
                    }
                }
                Section("Consola") {
                    Text(m.log.isEmpty ? "—" : m.log)
                        .font(.system(.caption, design: .monospaced))
                }
                Section {
                    Button("Cerrar juego") { m.cerrarJuego() }
                }
            }
            .navigationTitle("FFPanel")
            .overlay { if m.ocupado { ProgressView() } }
        }
    }
}

@main
struct PanelApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}
