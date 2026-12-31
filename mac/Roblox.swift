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
        var args = ["-n", "-a", copia.path]
        // Sem o chaveiro separado o jogo abre do mesmo jeito, mas o macOS pode pedir a senha das Chaves.
        if let casa = try? prepararChaveiro(pasta) { args += ["--env", "HOME=\(casa.path)"] }
        try Self.executar("/usr/bin/open", args + [link.absoluteString])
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
        // A copia nova tem outra assinatura, e o macOS pediria a senha do chaveiro feito pela antiga.
        let casa = pasta.appendingPathComponent("casa")
        if fm.fileExists(atPath: casa.path) { try fm.removeItem(at: casa) }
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

    // O Roblox guarda nas Chaves um login compartilhado com o Studio. Como todas as copias pediriam o mesmo item,
    // o macOS pede a senha a cada abertura. O macOS acha o chaveiro padrao pela variavel HOME: cada copia recebe
    // uma pasta com um chaveiro so dela, e as Chaves do usuario nao sao tocadas.
    private func prepararChaveiro(_ pasta: URL) throws -> URL {
        let fm = FileManager.default
        let casa = pasta.appendingPathComponent("casa")
        let biblioteca = casa.appendingPathComponent("Library")
        let chaveiro = biblioteca.appendingPathComponent("Keychains/conta.keychain-db").path
        let arquivoSenha = casa.appendingPathComponent("senha")
        let ambiente = ["HOME": casa.path]
        func security(_ args: String...) throws { try Self.executar("/usr/bin/security", args, ambiente: ambiente) }

        if let senha = try? String(contentsOf: arquivoSenha, encoding: .utf8), fm.fileExists(atPath: chaveiro),
           (try? security("unlock-keychain", "-p", senha, chaveiro)) != nil { return casa }
        // Nao existe ou nao abre mais: comeca de novo.
        if fm.fileExists(atPath: casa.path) { try fm.removeItem(at: casa) }
        for nome in ["Preferences", "Keychains"] {
            try fm.createDirectory(at: biblioteca.appendingPathComponent(nome), withIntermediateDirectories: true)
        }
        // O resto continua no lugar de sempre, para quem usa HOME para achar os arquivos do Roblox.
        let real = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        for nome in ["Roblox", "Logs", "Application Support", "Caches"] {
            try fm.createSymbolicLink(at: biblioteca.appendingPathComponent(nome), withDestinationURL: real.appendingPathComponent(nome))
        }
        let senha = UUID().uuidString
        try security("create-keychain", "-p", senha, chaveiro)
        try security("list-keychains", "-s", chaveiro)
        try security("default-keychain", "-s", chaveiro)
        try security("set-keychain-settings", chaveiro) // nao trancar sozinho
        // Por ultimo: marca que o chaveiro esta completo.
        guard fm.createFile(atPath: arquivoSenha.path, contents: Data(senha.utf8), attributes: [.posixPermissions: 0o600])
        else { throw Falha("Não consegui guardar o chaveiro da conta.") }
        return casa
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

    private static func executar(_ programa: String, _ args: [String], ambiente: [String: String] = [:]) throws {
        let p = Process(), erro = Pipe()
        p.environment = ProcessInfo.processInfo.environment.merging(ambiente) { $1 }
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

enum Atualizacao {
    private struct Resposta: Decodable { let version: String }

    static func instalador(_ original: URL) -> URL { original.appendingPathComponent("Contents/MacOS/RobloxPlayerInstaller.app") }

    static func instalada(_ original: URL) throws -> String {
        let info = original.appendingPathComponent("Contents/Info.plist")
        guard let dados = try? Data(contentsOf: info),
              let plist = try PropertyListSerialization.propertyList(from: dados, format: nil) as? [String: Any],
              let versao = plist["CFBundleShortVersionString"] as? String
        else { throw Falha("Não achei o Roblox em \(original.path). Instale pelo site do Roblox e tente de novo.") }
        return versao
    }

    // O mesmo endereco que o Roblox consulta ao iniciar.
    static func atual() async throws -> String {
        let url = URL(string: "https://clientsettingscdn.roblox.com/v2/client-version/MacPlayer")!
        let pedido = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        let (dados, resposta) = try await URLSession.shared.data(for: pedido)
        guard (resposta as? HTTPURLResponse)?.statusCode == 200 else { throw Falha("O Roblox não respondeu.") }
        return try JSONDecoder().decode(Resposta.self, from: dados).version
    }

    static func precisa(instalada: String, atual: String) -> Bool {
        instalada.compare(atual, options: .numeric) == .orderedAscending
    }
}

enum Janelas {
    // Devolve false se faltar a permissao (o macOS mostra o pedido). No macOS 27.3 ou mais novo ela pode valer
    // so para alguns apps, entao pedimos acesso apenas a estes. Os anteriores ignoram a segunda opcao.
    static func ladoALado(_ apps: [NSRunningApplication], em tela: NSScreen) -> Bool {
        let opcoes = ["AXTrustedCheckOptionPrompt": true, "AXTrustedCheckOptionTargetBundleIdentifier": apps.compactMap(\.bundleIdentifier)] as [String: Any] as CFDictionary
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

            // O Roblox tem um tamanho minimo. Se a janela ficou maior que o espaco dela, puxa para dentro da tela.
            var valor: CFTypeRef?, real = CGSize.zero
            guard AXUIElementCopyAttributeValue(janela, kAXSizeAttribute as CFString, &valor) == .success,
                  let valor, AXValueGetValue(valor as! AXValue, .cgSize, &real) else { continue }
            var dentro = caber(ponto, real, em: CGRect(x: area.minX, y: topo, width: area.width, height: area.height))
            if dentro != ponto { AXUIElementSetAttributeValue(janela, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &dentro)!) }
        }
        return true
    }

    static func caber(_ ponto: CGPoint, _ tamanho: CGSize, em area: CGRect) -> CGPoint {
        CGPoint(x: max(area.minX, min(ponto.x, area.maxX - tamanho.width)),
                y: max(area.minY, min(ponto.y, area.maxY - tamanho.height)))
    }
}
