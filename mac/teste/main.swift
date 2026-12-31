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
func chaveiro(_ c: UUID) -> String {
    (try? String(contentsOf: base.appendingPathComponent(Lancador.identificador(c) + ".chaveiro"), encoding: .utf8)) ?? ""
}
func link(_ t: String) -> URL {
    URL(string: "roblox-player:1+launchmode:play+gameinfo:\(t)+placelauncherurl:https%3A%2F%2Fwww.roblox.com%2F%3Fa%3D1")!
}
func abrir(_ c: UUID, _ t: String) throws {
    try? FileManager.default.removeItem(at: base.appendingPathComponent(Lancador.identificador(c)))
    try lancador.abrir(link(t), conta: c, nome: "Conta/\(t)".replacingOccurrences(of: "3", with: "1"), pasta: base.appendingPathComponent(c.uuidString))
}

let area = CGRect(x: 0, y: 30, width: 1440, height: 806)
conferir(Janelas.caber(CGPoint(x: 720, y: 30), CGSize(width: 800, height: 806), em: area) == CGPoint(x: 640, y: 30), "janela larga demais nao sai da tela")
conferir(Janelas.caber(CGPoint(x: 720, y: 433), CGSize(width: 800, height: 600), em: area) == CGPoint(x: 640, y: 236), "janela alta demais nao sai da tela")
conferir(Janelas.caber(CGPoint(x: 0, y: 30), CGSize(width: 2000, height: 900), em: area) == CGPoint(x: 0, y: 30), "janela maior que a tela mostra o comeco")

conferir(Atualizacao.precisa(instalada: "0.751.0.7511608", atual: "0.752.0.7520001"), "acha versao nova")
conferir(Atualizacao.precisa(instalada: "0.999.0.1", atual: "0.1000.0.1"), "compara versoes como numeros")
conferir(!Atualizacao.precisa(instalada: "0.751.0.7511608", atual: "0.751.0.7511608"), "mesma versao nao atualiza")
let oficial = URL(fileURLWithPath: "/Applications/Roblox.app")
if FileManager.default.fileExists(atPath: oficial.path) {
    conferir(FileManager.default.fileExists(atPath: Atualizacao.instalador(oficial).path), "o Roblox instalado traz o atualizador")
}

do {
    try abrir(a, "T1")
    try abrir(b, "T2")
    conferir(anotado(a) == link("T1").absoluteString, "conta 1 abriu com o link dela")
    conferir(anotado(b) == link("T2").absoluteString, "conta 2 abriu com o link dela")
    conferir(chaveiro(a).contains(a.uuidString) && chaveiro(b).contains(b.uuidString), "cada conta usa o proprio chaveiro")
    let pidA = Lancador.abertos(a).first?.processIdentifier, pidB = Lancador.abertos(b).first?.processIdentifier
    conferir(pidA != nil && pidB != nil && pidA != pidB, "as duas estao abertas ao mesmo tempo")
    try abrir(a, "T3") // mesma conta de novo: troca a janela dela e reaproveita a copia
    conferir(anotado(a) == link("T3").absoluteString, "conta 1 reabriu em outro jogo")
    conferir(chaveiro(a).contains(a.uuidString), "conta 1 reabriu com o mesmo chaveiro")
    conferir(Lancador.abertos(b).first?.processIdentifier == pidB, "conta 2 continuou aberta")
    try "senha errada".write(to: base.appendingPathComponent(a.uuidString + "/casa/senha"), atomically: true, encoding: .utf8)
    try abrir(a, "T5")
    let refeita = try String(contentsOf: base.appendingPathComponent(a.uuidString + "/casa/senha"), encoding: .utf8)
    conferir(anotado(a) == link("T5").absoluteString && refeita != "senha errada" && chaveiro(a).contains(a.uuidString), "chaveiro que nao abre e refeito")
    // Roblox atualizado: a copia muda de assinatura, entao o chaveiro precisa ser novo.
    let senha = base.appendingPathComponent(a.uuidString + "/casa/senha")
    let antes = try String(contentsOf: senha, encoding: .utf8)
    try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSinceNow: 60)],
                                          ofItemAtPath: lancador.original.appendingPathComponent("Contents/Info.plist").path)
    try abrir(a, "T4")
    conferir(anotado(a) == link("T4").absoluteString, "conta 1 abriu depois de o Roblox atualizar")
    conferir(try String(contentsOf: senha, encoding: .utf8) != antes && chaveiro(a).contains(a.uuidString), "chaveiro refeito com a copia nova")
    try Lancador.fechar(a)
    try Lancador.fechar(b)
    conferir(kill(pidB!, 0) != 0, "fechou as instancias")
} catch { conferir(false, error.localizedDescription) }
