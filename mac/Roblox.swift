import AppKit

struct Falha: LocalizedError {
    let errorDescription: String?
    init(_ texto: String) { errorDescription = texto }
}

// Abre uma instancia do Roblox por conta. O macOS separa o login pelo identificador do app,
// entao cada conta usa uma copia propria do Roblox. O app original nunca e alterado.
struct Lancador {
    static let prefixo = "app.multiblox.roblox."
    static let idOficial = "com.roblox.RobloxPlayer"
    static let semaforo = "/RobloxPlayerUniq" // o Roblox usa este nome para detectar outra instancia

    let original: URL

    static func identificador(_ conta: UUID) -> String {
        prefixo + conta.uuidString.lowercased().replacingOccurrences(of: "-", with: "")
    }

    static func abertos(_ conta: UUID) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: identificador(conta))
    }

    static func todosAbertos() -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter {
            $0.bundleIdentifier == idOficial || $0.bundleIdentifier?.hasPrefix(prefixo) == true
        }
    }

    // Bloqueia ate terminar. Chame sempre da mesma fila: aberturas simultaneas disputam o semaforo.
    func abrir(_ link: URL, conta: UUID, nome: String, pasta: URL) throws {
        guard FileManager.default.fileExists(atPath: original.path) else {
            throw Falha("Não achei o Roblox em \(original.path). Instale pelo site do Roblox e tente de novo.")
        }
        try Self.fechar(conta) // a mesma conta nao joga em dois lugares
        let copia = try prepararCopia(conta: conta, nome: nome, pasta: pasta)
        sem_unlink(Self.semaforo)
        try Self.executar("/usr/bin/open", ["-n", "-a", copia.path, link.absoluteString])
        // Espera este Roblox criar o semaforo e o remove, para a proxima conta poder abrir.
        for _ in 0..<60 where sem_unlink(Self.semaforo) != 0 { usleep(250_000) }
    }

    static func fechar(_ conta: UUID) throws {
        for app in abertos(conta) {
            let pid = app.processIdentifier
            app.terminate()
            if !esperarFim(pid) { kill(pid, SIGKILL) }
            if !esperarFim(pid) { throw Falha("Não consegui fechar o Roblox que já estava aberto nesta conta.") }
        }
    }

    private static func esperarFim(_ pid: pid_t) -> Bool {
        for _ in 0..<50 {
            if kill(pid, 0) != 0 { return true }
            usleep(100_000)
        }
        return false
    }

    // Reaproveita a copia enquanto o Roblox original nao for atualizado.
    private func prepararCopia(conta: UUID, nome: String, pasta: URL) throws -> URL {
        let fm = FileManager.default
        let dir = pasta.appendingPathComponent("roblox")
        let limpo = nome.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        let copia = dir.appendingPathComponent("Roblox - \(limpo).app")
        let marca = dir.appendingPathComponent("versao.txt")
        let versao = try versaoOriginal()
        if fm.fileExists(atPath: copia.path), (try? String(contentsOf: marca, encoding: .utf8)) == versao { return copia }

        if fm.fileExists(atPath: dir.path) { try fm.removeItem(at: dir) }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        try fm.copyItem(at: original, to: copia) // em APFS e um clone: quase nao ocupa disco

        let info = copia.appendingPathComponent("Contents/Info.plist")
        guard var plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: info), format: nil) as? [String: Any]
        else { throw Falha("O Info.plist do Roblox tem um formato inesperado.") }
        plist["CFBundleIdentifier"] = Self.identificador(conta)
        plist["CFBundleName"] = "Roblox - \(nome)"
        plist["CFBundleDisplayName"] = "Roblox - \(nome)"
        plist["LSMultipleInstancesProhibited"] = false
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: info)

        try Self.executar("/usr/bin/xattr", ["-cr", copia.path])
        // Mudar o Info.plist invalida a assinatura, e o macOS nao abre app com assinatura invalida.
        try Self.executar("/usr/bin/codesign", ["--force", "--deep", "--sign", "-", copia.path])
        try versao.write(to: marca, atomically: true, encoding: .utf8) // por ultimo: marca que a copia esta completa
        return copia
    }

    private func versaoOriginal() throws -> String {
        let info = original.appendingPathComponent("Contents/Info.plist")
        let plist = try PropertyListSerialization.propertyList(from: Data(contentsOf: info), format: nil) as? [String: Any]
        let data = try FileManager.default.attributesOfItem(atPath: info.path)[.modificationDate] as? Date
        return "\(plist?["CFBundleShortVersionString"] ?? "?") \(plist?["CFBundleVersion"] ?? "?") \(data?.timeIntervalSince1970 ?? 0)"
    }

    // Login e preferencias que o macOS guardou para a copia desta conta.
    static func apagarDados(_ conta: UUID) {
        let id = identificador(conta)
        let biblioteca = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        for item in ["HTTPStorages/\(id)", "HTTPStorages/\(id).binarycookies", "Preferences/\(id).plist",
                     "WebKit/\(id)", "Caches/\(id)", "Saved Application State/\(id).savedState"] {
            try? FileManager.default.removeItem(at: biblioteca.appendingPathComponent(item))
        }
    }

    private static func executar(_ programa: String, _ args: [String]) throws {
        let p = Process(), erro = Pipe()
        p.executableURL = URL(fileURLWithPath: programa)
        p.arguments = args
        p.standardOutput = FileHandle.nullDevice
        p.standardError = erro
        try p.run()
        let texto = String(decoding: erro.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        p.waitUntilExit()
        if p.terminationStatus != 0 {
            throw Falha("\(URL(fileURLWithPath: programa).lastPathComponent) falhou: \(texto.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
    }
}

enum Janelas {
    // Devolve false se faltar a permissao de Acessibilidade (o macOS mostra o pedido).
    static func ladoALado(_ apps: [NSRunningApplication], em tela: NSScreen) -> Bool {
        let opcoes = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(opcoes) else { return false }

        let janelas: [AXUIElement] = apps.compactMap { app in
            var valor: CFTypeRef?
            AXUIElementCopyAttributeValue(AXUIElementCreateApplication(app.processIdentifier), kAXWindowsAttribute as CFString, &valor)
            return (valor as? [AXUIElement])?.first
        }
        if janelas.isEmpty { return true }

        let area = tela.visibleFrame
        let alturaPrincipal = NSScreen.screens.first?.frame.height ?? tela.frame.height
        let topo = alturaPrincipal - area.maxY // a Acessibilidade conta o Y de cima para baixo
        let colunas = Int(Double(janelas.count).squareRoot().rounded(.up))
        let linhas = (janelas.count + colunas - 1) / colunas
        var tamanho = CGSize(width: area.width / CGFloat(colunas), height: area.height / CGFloat(linhas))
        for (i, janela) in janelas.enumerated() {
            var ponto = CGPoint(x: area.minX + CGFloat(i % colunas) * tamanho.width, y: topo + CGFloat(i / colunas) * tamanho.height)
            AXUIElementSetAttributeValue(janela, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &ponto)!)
            AXUIElementSetAttributeValue(janela, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &tamanho)!)
        }
        return true
    }
}
