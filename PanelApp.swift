import SwiftUI
import CryptoKit

@main
struct PanelApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

// ===== EDITA AQUÍ SI HACE FALTA =====
let GAME_ID = "com.dts.freefireth"   // FF Max = com.dts.freefiremax

struct Patch: Identifiable {
    let prefijo: String
    let nombre: String
    let rutas: [String]
    var id: String { prefijo }
}

let PARCHES: [Patch] = [
    Patch(prefijo: "holo_", nombre: "Hologramas", rutas: ["Documents/regedit"]),
    Patch(prefijo: "aim_",  nombre: "Aimbot",     rutas: ["Documents/regedit"])
]
// =====================================

func archivos(_ p: Patch) -> [(URL, String)] {
    let base = Bundle.main.bundleURL
    let names = (try? FileManager.default.contentsOfDirectory(atPath: base.path)) ?? []
    return names.filter { $0.hasPrefix(p.prefijo) && $0.count > p.prefijo.count }
        .map { (base.appendingPathComponent($0), String($0.dropFirst(p.prefijo.count))) }
}

struct Err: LocalizedError {
    let msg: String
    init(_ m: String) { msg = m }
    var errorDescription: String? { msg }
}

func sh(_ path: String, _ args: [String]) {
    var pid: pid_t = 0
    var argv: [UnsafeMutablePointer<CChar>?] = ([path] + args).map { strdup($0) }
    argv.append(nil)
    _ = posix_spawn(&pid, path, nil, nil, argv, environ)
}

enum E {
    static let fm = FileManager.default
    static var docs: URL { fm.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static var bak: URL { docs.appendingPathComponent("backup") }

    static func cont(_ bundle: Bool) -> URL? {
        let base = bundle ? "/private/var/containers/Bundle/Application"
                          : "/var/mobile/Containers/Data/Application"
        guard let ds = try? fm.contentsOfDirectory(atPath: base) else { return nil }
        for d in ds {
            let m = base + "/" + d + "/.com.apple.mobile_container_manager.metadata.plist"
            guard let dict = NSDictionary(contentsOfFile: m),
                  dict["MCMMetadataIdentifier"] as? String == GAME_ID else { continue }
            return URL(fileURLWithPath: base + "/" + d)
        }
        return nil
    }

    static func root(_ r: String) -> URL? {
        if r.hasPrefix("bundle:") {
            guard let c = cont(true),
                  let a = (try? fm.contentsOfDirectory(atPath: c.path))?
                        .first(where: { $0.hasSuffix(".app") }) else { return nil }
            return c.appendingPathComponent(a).appendingPathComponent(String(r.dropFirst(7)))
        }
        return cont(false)?.appendingPathComponent(r)
    }

    static func hash(_ u: URL) -> String? {
        guard let d = try? Data(contentsOf: u) else { return nil }
        return SHA256.hash(data: d).compactMap { String(format: "%02x", $0) }.joined()
    }

    static func applied(_ p: Patch) -> Bool {
        let fs = archivos(p)
        if fs.isEmpty { return false }
        for r in p.rutas {
            guard let root = root(r) else { return false }
            for (src, nombre) in fs {
                guard let a = hash(src),
                      let b = hash(root.appendingPathComponent(nombre)),
                      a == b else { return false }
            }
        }
        return true
    }

    static func set(_ p: Patch, on: Bool) throws {
        let fs = archivos(p)
        guard !fs.isEmpty else { throw Err("No hay archivos con prefijo \(p.prefijo)") }
        for r in p.rutas {
            guard let root = root(r) else { throw Err("No encuentro la ruta \(r)") }
            if on { try fm.createDirectory(at: root, withIntermediateDirectories: true) }
            let bd = bak.appendingPathComponent(p.prefijo)
                .appendingPathComponent(r.replacingOccurrences(of: "/", with: "_")
                                         .replacingOccurrences(of: ":", with: "_"))
            try fm.createDirectory(at: bd, withIntermediateDirectories: true)
            for (src, nombre) in fs {
                let dest = root.appendingPathComponent(nombre)
                let b = bd.appendingPathComponent(nombre)
                let marca = bd.appendingPathComponent(nombre + ".nuevo")
                if on {
                    if fm.fileExists(atPath: dest.path) {
                        if !fm.fileExists(atPath: b.path) { try fm.copyItem(at: dest, to: b) }
                    } else if !fm.fileExists(atPath: marca.path) {
                        fm.createFile(atPath: marca.path, contents: Data())
                    }
                    try? fm.removeItem(at: dest)
                    try fm.copyItem(at: src, to: dest)
                    try? fm.setAttributes([.posixPermissions: 0o644,
                                           .ownerAccountName: "mobile",
                                           .groupOwnerAccountName: "mobile"],
                                          ofItemAtPath: dest.path)
                } else {
                    if fm.fileExists(atPath: marca.path) {
                        try? fm.removeItem(at: dest)
                        try? fm.removeItem(at: marca)
                    } else if fm.fileExists(atPath: b.path) {
                        try? fm.removeItem(at: dest)
                        try fm.copyItem(at: b, to: dest)
                    }
                }
            }
        }
    }
}

struct ContentView: View {
    @State private var on: Set<String> = []
    @State private var log = ""
    @State private var err: String?

    var body: some View {
        NavigationView {
            List {
                Section("Juego: \(GAME_ID)") {
                    ForEach(PARCHES) { p in
                        Toggle(p.nombre, isOn: Binding(
                            get: { on.contains(p.id) },
                            set: { v in run(p, v) }
                        ))
                    }
                }
                Section("Registro") {
                    ScrollView {
                        Text(log).font(.caption2.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 150)
                }
            }
            .navigationTitle("Mi Panel")
            .toolbar {
                Button("Restaurar todo") {
                    for p in PARCHES where on.contains(p.id) { run(p, false) }
                }
            }
        }
        .onAppear(perform: refresh)
        .alert("Error", isPresented: Binding(get: { err != nil },
                                            set: { if !$0 { err = nil } })) {
            Button("OK") {}
        } message: { Text(err ?? "") }
    }

    func run(_ p: Patch, _ v: Bool) {
        do {
            try E.set(p, on: v)
            add((v ? "ON  " : "OFF ") + p.nombre)
            sh("/usr/bin/killall", ["FreeFire"])
            sh("/usr/bin/killall", ["FreeFireMax"])
        } catch {
            err = error.localizedDescription
        }
        refresh()
    }

    func refresh() { on = Set(PARCHES.filter { E.applied($0) }.map(\.id)) }

    func add(_ s: String) {
        log = String((s + "\n" + log).prefix(4000))
    }
}
