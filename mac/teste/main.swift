import AppKit

func conferir(_ ok: Bool, _ texto: String) {
    print(ok ? "ok: \(texto)" : "::error::FALHOU: \(texto)")
    if !ok { exit(1) }
}

let base = URL(fileURLWithPath: "/tmp/multiblox-teste")
let lancador = Lancador(original: base.appendingPathComponent("Roblox.app"))
let a = UUID(), b = UUID()

func anotado(_ c: UUID) -> String? {
    for _ in 0..<40 {
        if let t = try? String(contentsOf: base.appendingPathComponent(Lancador.identificador(c)), encoding: .utf8) { return t }
        usleep(250_000)
    }
    return nil
}
func link(_ t: String) -> URL {
    URL(string: "roblox-player:1+launchmode:play+gameinfo:\(t)+placelauncherurl:https%3A%2F%2Fwww.roblox.com%2F%3Fa%3D1")!
}
func abrir(_ c: UUID, _ t: String) throws {
    try? FileManager.default.removeItem(at: base.appendingPathComponent(Lancador.identificador(c)))
    try lancador.abrir(link(t), conta: c, nome: "Conta/\(t)".replacingOccurrences(of: "3", with: "1"), pasta: base.appendingPathComponent(c.uuidString))
}

do {
    try abrir(a, "T1")
    try abrir(b, "T2")
    conferir(anotado(a) == link("T1").absoluteString, "conta 1 abriu com o link dela")
    conferir(anotado(b) == link("T2").absoluteString, "conta 2 abriu com o link dela")
    let pidA = Lancador.abertos(a).first?.processIdentifier, pidB = Lancador.abertos(b).first?.processIdentifier
    conferir(pidA != nil && pidB != nil && pidA != pidB, "as duas estao abertas ao mesmo tempo")
    try abrir(a, "T3") // mesma conta de novo: troca a janela dela e reaproveita a copia
    conferir(anotado(a) == link("T3").absoluteString, "conta 1 reabriu em outro jogo")
    conferir(Lancador.abertos(b).first?.processIdentifier == pidB, "conta 2 continuou aberta")
    try Lancador.fechar(a)
    try Lancador.fechar(b)
    conferir(kill(pidB!, 0) != 0, "fechou as instancias")
} catch { conferir(false, error.localizedDescription) }
