import Foundation
import Network

// O site gera um tiquete de login e o Roblox o recusa (erro 403) se o jogo chegar por outro endereco
// publico. Em redes com IPv4 e IPv6, como o hotspot do iPhone, o WebKit pode sair por um e o jogo pelo outro.
// Este proxy local faz o navegador usar a mesma ordem de enderecos do jogo: a do getaddrinfo.
// So atende roblox.com e so repassa bytes: a criptografia continua entre o navegador e o site.
final class Rota {
    static let dominio = "roblox.com"

    private let fila = DispatchQueue(label: "rota-roblox")
    private let escuta: NWListener
    let porta: NWEndpoint.Port

    init?() {
        let opcoes = NWParameters.tcp
        opcoes.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any) // inacessivel para outras maquinas
        guard let escuta = try? NWListener(using: opcoes) else { return nil }
        let pronta = DispatchSemaphore(value: 0)
        escuta.stateUpdateHandler = { estado in
            switch estado {
            case .ready, .failed, .cancelled: pronta.signal()
            default: break
            }
        }
        let fila = self.fila
        escuta.newConnectionHandler = { cliente in
            cliente.start(queue: fila)
            Self.lerPedido(cliente, Data(), fila)
        }
        escuta.start(queue: fila)
        guard pronta.wait(timeout: .now() + 3) == .success, let porta = escuta.port, porta.rawValue != 0 else {
            escuta.cancel()
            return nil
        }
        self.escuta = escuta
        self.porta = porta
    }

    deinit { escuta.cancel() }

    var proxy: ProxyConfiguration {
        var p = ProxyConfiguration(httpCONNECTProxy: .hostPort(host: "127.0.0.1", port: porta))
        p.matchDomains = [Self.dominio]
        p.allowFailover = true // se o proxy falhar, o site ainda abre
        return p
    }

    static func permitido(_ host: String) -> Bool {
        let h = host.lowercased()
        return h == dominio || h.hasSuffix("." + dominio)
    }

    private static func lerPedido(_ cliente: NWConnection, _ lido: Data, _ fila: DispatchQueue) {
        cliente.receive(minimumIncompleteLength: 1, maximumLength: 8192) { dados, _, fim, erro in
            let tudo = lido + (dados ?? Data())
            guard let corte = tudo.range(of: Data("\r\n\r\n".utf8)) else {
                if fim || erro != nil || tudo.count > 16384 { cliente.cancel() } else { lerPedido(cliente, tudo, fila) }
                return
            }
            let linha = String(decoding: tudo[..<corte.lowerBound], as: UTF8.self).components(separatedBy: "\r\n")[0]
            let partes = linha.split(separator: " ")
            let alvo = partes.count == 3 ? partes[1].split(separator: ":") : []
            guard partes.first == "CONNECT", alvo.count == 2, alvo[1] == "443", permitido(String(alvo[0])) else {
                responder(cliente, "403 Forbidden")
                return
            }
            let resto = Data(tudo[corte.upperBound...])
            DispatchQueue.global(qos: .userInitiated).async {
                let enderecos = resolver(String(alvo[0]))
                fila.async { conectar(cliente, enderecos[...], resto, fila) }
            }
        }
    }

    private static func responder(_ cliente: NWConnection, _ estado: String) {
        cliente.send(content: Data("HTTP/1.1 \(estado)\r\nContent-Length: 0\r\n\r\n".utf8),
                     completion: .contentProcessed { _ in cliente.cancel() })
    }

    // Enderecos numericos, na ordem de preferencia do macOS.
    static func resolver(_ host: String) -> [String] {
        var dicas = addrinfo(), lista: UnsafeMutablePointer<addrinfo>?
        dicas.ai_socktype = SOCK_STREAM
        guard getaddrinfo(host, "443", &dicas, &lista) == 0 else { return [] }
        defer { freeaddrinfo(lista) }
        var achados: [String] = []
        var item = lista
        while let a = item?.pointee {
            var texto = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(a.ai_addr, a.ai_addrlen, &texto, socklen_t(texto.count), nil, 0, NI_NUMERICHOST) == 0 {
                achados.append(String(cString: texto))
            }
            item = a.ai_next
        }
        return achados
    }

    private static func conectar(_ cliente: NWConnection, _ enderecos: ArraySlice<String>, _ resto: Data, _ fila: DispatchQueue) {
        guard let endereco = enderecos.first else { responder(cliente, "502 Bad Gateway"); return }
        let site = NWConnection(host: NWEndpoint.Host(endereco), port: 443, using: .tcp)
        var decidido = false
        let proximo = {
            if decidido { return }
            decidido = true
            site.cancel()
            conectar(cliente, enderecos.dropFirst(), resto, fila)
        }
        site.stateUpdateHandler = { estado in
            switch estado {
            case .ready:
                if decidido { return }
                decidido = true
                cliente.send(content: Data("HTTP/1.1 200 OK\r\n\r\n".utf8), completion: .contentProcessed { _ in })
                if !resto.isEmpty { site.send(content: resto, completion: .contentProcessed { _ in }) }
                repassar(cliente, site)
                repassar(site, cliente)
            case .waiting, .failed: proximo()
            default: break
            }
        }
        site.start(queue: fila)
        fila.asyncAfter(deadline: .now() + 5, execute: proximo)
    }

    private static func repassar(_ de: NWConnection, _ para: NWConnection) {
        de.receive(minimumIncompleteLength: 1, maximumLength: 65536) { dados, _, fim, erro in
            if let dados, !dados.isEmpty {
                para.send(content: dados, completion: .contentProcessed { falha in
                    if falha != nil || erro != nil { de.cancel(); para.cancel() }
                    else if fim { encerrar(para) }
                    else { repassar(de, para) }
                })
            } else if fim && erro == nil { encerrar(para) }
            else { de.cancel(); para.cancel() }
        }
    }

    // Avisa que nao ha mais dados neste sentido; o outro sentido termina sozinho.
    private static func encerrar(_ c: NWConnection) {
        c.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in })
    }
}
