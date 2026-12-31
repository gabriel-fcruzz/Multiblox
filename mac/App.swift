import CryptoKit
import SwiftUI
import WebKit

@main
struct MultibloxApp: App {
    @StateObject private var modelo = Modelo()

    var body: some Scene {
        Window("Multiblox", id: "principal") {
            Tela().environmentObject(modelo).frame(minWidth: 800, minHeight: 500)
        }
        .defaultSize(width: 1200, height: 760)
    }
}

struct Conta: Identifiable, Hashable {
    let id: UUID
    let nome: String
    let pasta: URL
}

@MainActor
final class Modelo: NSObject, ObservableObject, WKNavigationDelegate, WKUIDelegate {
    static let raiz = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Multiblox/contas")
    static let original = URL(fileURLWithPath: "/Applications/Roblox.app")

    @Published var contas: [Conta] = []
    @Published var selecionada: UUID?
    @Published var abrindo: [String] = []
    @Published var abertas: Set<UUID> = []
    @Published var aviso: String?
    // Estado da Tela. Fica aqui porque o @State do SDK 27 so compila com o Xcode completo.
    @Published var pedindoNome = false
    @Published var nome = ""
    @Published var removendo = false
    @Published var fechando = false

    private var navegadores: [UUID: WKWebView] = [:]
    private let fila = DispatchQueue(label: "abrir-roblox") // uma abertura por vez
    private var relogio: Timer?
    private let rota = Rota() // o site e o jogo precisam sair pelo mesmo endereco

    var conta: Conta? { contas.first { $0.id == selecionada } }

    override init() {
        super.init()
        carregar()
        relogio = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.atualizar() }
        }
    }

    private func atualizar() {
        let agora = Set(contas.map(\.id).filter { !Lancador.abertos($0).isEmpty })
        if agora != abertas { abertas = agora }
    }

    private func carregar() {
        do {
            let fm = FileManager.default
            try fm.createDirectory(at: Self.raiz, withIntermediateDirectories: true)
            var achadas: [(Conta, Date)] = []
            for pasta in try fm.contentsOfDirectory(at: Self.raiz, includingPropertiesForKeys: [.creationDateKey]) {
                guard let id = UUID(uuidString: pasta.lastPathComponent) else { continue }
                if let nome = try? String(contentsOf: pasta.appendingPathComponent("nome.txt"), encoding: .utf8) {
                    let criada = try pasta.resourceValues(forKeys: [.creationDateKey]).creationDate ?? .distantPast
                    achadas.append((Conta(id: id, nome: nome, pasta: pasta), criada))
                } else {
                    Task { await apagar(id, pasta) } // resto de uma conta removida
                }
            }
            contas = achadas.sorted { $0.1 < $1.1 }.map(\.0)
        } catch { aviso = error.localizedDescription }
    }

    func adicionar(_ nome: String) {
        let limpo = String(nome.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        if limpo.isEmpty { return }
        let id = UUID()
        let nova = Conta(id: id, nome: limpo, pasta: Self.raiz.appendingPathComponent(id.uuidString))
        do {
            try FileManager.default.createDirectory(at: nova.pasta, withIntermediateDirectories: true)
            try limpo.write(to: nova.pasta.appendingPathComponent("nome.txt"), atomically: true, encoding: .utf8)
            contas.append(nova)
            selecionada = id
        } catch { aviso = error.localizedDescription }
    }

    func remover(_ c: Conta) {
        do { try FileManager.default.removeItem(at: c.pasta.appendingPathComponent("nome.txt")) }
        catch { aviso = error.localizedDescription; return }
        contas.removeAll { $0.id == c.id }
        selecionada = nil
        navegadores.removeValue(forKey: c.id)?.stopLoading()
        fila.async {
            do { try Lancador.fechar(c.id) }
            catch { return } // o que sobrar sai na proxima abertura do app
            Task { await self.apagar(c.id, c.pasta) }
        }
    }

    // A pasta sai por ultimo: se algo falhar, a limpeza e refeita na proxima abertura.
    private func apagar(_ id: UUID, _ pasta: URL) async {
        for _ in 0..<10 {
            do {
                try await WKWebsiteDataStore.remove(forIdentifier: id)
                Lancador.apagarDados(id)
                try FileManager.default.removeItem(at: pasta)
                return
            } catch { try? await Task.sleep(for: .milliseconds(500)) } // o navegador demora para soltar os dados
        }
    }

    func navegador(_ id: UUID, abrir url: URL = URL(string: "https://www.roblox.com/home")!) -> WKWebView {
        if let web = navegadores[id] { return web }
        let config = WKWebViewConfiguration()
        config.websiteDataStore = WKWebsiteDataStore(forIdentifier: id) // cookies e login separados por conta
        if let rota { config.websiteDataStore.proxyConfigurations = [rota.proxy] }
        let safari = Bundle(path: "/Applications/Safari.app")?.infoDictionary?["CFBundleShortVersionString"] as? String
        config.applicationNameForUserAgent = "Version/\(safari ?? "18.0") Safari/605.1.15"
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = self
        web.uiDelegate = self
        web.allowsBackForwardNavigationGestures = true
        web.load(URLRequest(url: url))
        navegadores[id] = web
        return web
    }

    // Leva todas as contas para a pagina atual; o clique em Jogar continua sendo seu.
    func mesmoJogo() {
        guard let atual = selecionada, let url = navegadores[atual]?.url, url.scheme == "https",
              url.host == "www.roblox.com", url.path.contains("/games/") else {
            aviso = "Abra primeiro a página de um jogo na conta selecionada."
            return
        }
        for c in contas where c.id != atual {
            if let web = navegadores[c.id] { web.load(URLRequest(url: url)) } else { _ = navegador(c.id, abrir: url) }
        }
    }

    func ladoALado() {
        guard let tela = NSApp.keyWindow?.screen ?? NSScreen.main else { return }
        let jogos = contas.flatMap { Lancador.abertos($0.id) } // o Roblox original fica de fora: nao precisa de permissao
        if jogos.isEmpty { aviso = "Abra pelo menos uma conta primeiro."; return }
        if !Janelas.ladoALado(jogos, em: tela) {
            aviso = "Falta permitir que o Multiblox mova as janelas do Roblox.\n\nEm Ajustes do Sistema > Privacidade e Segurança > Ignorar Proteção do Sistema e dos Apps, clique em +, escolha o Multiblox e depois Escolher Apps, com os \"Roblox - (conta)\". Não precisa liberar o Mac inteiro. Depois clique aqui de novo.\n\nEm versões anteriores à 27.3, a tela se chama Acessibilidade."
        }
    }

    func fecharTudo() { Lancador.todosAbertos().forEach { $0.terminate() } }

    // Abrir o Roblox nao basta: ele so procura atualizacao ao iniciar, e costuma ja estar aberto em segundo plano.
    func atualizarRoblox() {
        Task {
            do {
                let instalada = try Atualizacao.instalada(Self.original), atual = try await Atualizacao.atual()
                if !Atualizacao.precisa(instalada: instalada, atual: atual) {
                    aviso = "O Roblox já está na versão mais recente (\(instalada))."
                } else if !NSWorkspace.shared.open(Atualizacao.instalador(Self.original)) {
                    aviso = "Há uma versão nova (\(atual)), mas não consegui abrir o atualizador do Roblox. Instale pelo site do Roblox."
                }
            } catch { aviso = "Não consegui verificar a versão do Roblox.\n\(error.localizedDescription)" }
        }
    }

    private func jogar(_ link: URL, _ c: Conta) {
        abrindo.append(c.nome)
        fila.async {
            var erro: String?
            do { try Lancador(original: Self.original).abrir(link, conta: c.id, nome: c.nome, pasta: c.pasta) }
            catch let e { erro = e.localizedDescription }
            let mensagem = erro
            Task { @MainActor in
                if let i = self.abrindo.firstIndex(of: c.nome) { self.abrindo.remove(at: i) }
                if let mensagem { self.aviso = "Não consegui abrir o Roblox de \"\(c.nome)\".\n\(mensagem)" }
            }
        }
    }

    // O botao Jogar do site chama um link roblox-player:. Ele e entregue a copia desta conta.
    func webView(_ web: WKWebView, decidePolicyFor acao: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = acao.request.url, let esquema = url.scheme?.lowercased(),
              esquema == "roblox-player" || esquema == "roblox" else { return .allow }
        if let host = web.url?.host, host == "roblox.com" || host.hasSuffix(".roblox.com"),
           let id = navegadores.first(where: { $0.value === web })?.key, let c = contas.first(where: { $0.id == id }) {
            jogar(url, c)
        }
        return .cancel
    }

    // O WebKit cifra com esta chave as chaves que o site guarda. Sem resposta aqui, ele usa as Chaves do macOS,
    // que pedem a senha a cada versao do app, porque a assinatura muda. Sao metodos nao documentados do WebKit:
    // se um dia sumirem, volta o comportamento padrao.
    @objc(_webCryptoMasterKeyForWebView:) func chaveDoSite(_ web: WKWebView) -> NSData? { Self.chaveMestra as NSData? }
    @objc(_webCryptoMasterKeyForWebView:completionHandler:) func chaveDoSite(_ web: WKWebView, _ pronto: @escaping (NSData?) -> Void) {
        pronto(Self.chaveMestra as NSData?)
    }

    private static let chaveMestra: Data? = {
        let arquivo = raiz.deletingLastPathComponent().appendingPathComponent("chave-do-site")
        if let salva = try? Data(contentsOf: arquivo), salva.count == 16 { return salva }
        let nova = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
        let criou = FileManager.default.createFile(atPath: arquivo.path, contents: nova, attributes: [.posixPermissions: 0o600])
        return criou ? nova : nil
    }()

    // Links que abririam outra janela abrem no mesmo navegador.
    func webView(_ web: WKWebView, createWebViewWith config: WKWebViewConfiguration, for acao: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        web.load(acao.request)
        return nil
    }
}

struct Navegador: NSViewRepresentable {
    let web: WKWebView

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ area: NSView, context: Context) {
        if web.superview === area { return }
        area.subviews.forEach { $0.removeFromSuperview() }
        web.frame = area.bounds
        web.autoresizingMask = [.width, .height]
        area.addSubview(web)
    }
}

struct Tela: View {
    @EnvironmentObject var modelo: Modelo

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 8) {
                List(modelo.contas, selection: $modelo.selecionada) { c in
                    Label(c.nome, systemImage: modelo.abertas.contains(c.id) ? "gamecontroller.fill" : "person")
                }
                Text(modelo.abrindo.isEmpty ? "Contas jogando: \(modelo.abertas.count)"
                     : "Abrindo \(modelo.abrindo.joined(separator: ", "))...")
                    .font(.callout).foregroundStyle(.secondary)
                VStack(spacing: 6) {
                    botao("Adicionar conta") { modelo.nome = ""; modelo.pedindoNome = true }
                    botao("Remover conta") { modelo.removendo = true }.disabled(modelo.conta == nil)
                    botao("Abrir este jogo em todas") { modelo.mesmoJogo() }
                    botao("Janelas lado a lado") { modelo.ladoALado() }
                    botao("Atualizar Roblox") { modelo.atualizarRoblox() }
                    botao("Fechar todos os Roblox") { modelo.fechando = true }
                }
                .padding([.horizontal, .bottom], 10)
            }
            .navigationSplitViewColumnWidth(230)
        } detail: {
            if let c = modelo.conta {
                Navegador(web: modelo.navegador(c.id))
            } else {
                Text("Adicione uma conta, faça login no Roblox\ne clique em Jogar em qualquer jogo.\n\nRepita com outra conta para abrir outra instância.")
                    .font(.title3).multilineTextAlignment(.center)
            }
        }
        .alert("Nova conta", isPresented: $modelo.pedindoNome) {
            TextField("Apelido", text: $modelo.nome)
            Button("Adicionar") { modelo.adicionar(modelo.nome) }
            Button("Cancelar", role: .cancel) {}
        }
        .alert("Remover \"\(modelo.conta?.nome ?? "")\"?", isPresented: $modelo.removendo) {
            Button("Remover", role: .destructive) { if let c = modelo.conta { modelo.remover(c) } }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("O login salvo aqui será apagado e o Roblox desta conta será fechado. A conta no Roblox não é afetada.")
        }
        .alert("Fechar todas as janelas do Roblox agora?", isPresented: $modelo.fechando) {
            Button("Fechar todas", role: .destructive) { modelo.fecharTudo() }
            Button("Cancelar", role: .cancel) {}
        }
        .alert("Multiblox", isPresented: Binding(get: { modelo.aviso != nil }, set: { if !$0 { modelo.aviso = nil } })) {
            Button("OK") {}
        } message: { Text(modelo.aviso ?? "") }
    }

    private func botao(_ texto: String, _ acao: @escaping () -> Void) -> some View {
        Button(action: acao) { Text(texto).frame(maxWidth: .infinity) }.controlSize(.large)
    }
}
