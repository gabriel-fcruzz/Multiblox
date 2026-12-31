# Resumo: Multiblox para Mac

Para continuar o trabalho numa sessão local no Mac. Escrito em 31/12/2026.

## Situação

- **Windows** (`Program.cs`): pronto e testado pelo dono do projeto com o Roblox real. A última versão está na `main`, com a correção do Roblox escondido na bandeja (PR #2, commit `0da2f8d`). Não mexer.
- **Mac** (pasta `mac/`): funciona com o Roblox real, com quatro contas juntas, e todos os botões foram usados, menos **Abrir este jogo em todas**. Entrou na `main` pelo PR #4.

Verificado num Mac do GitHub Actions, com um Roblox falso:

- compila para Apple Silicon e Intel, e o app abre;
- duas contas ficam abertas juntas, cada uma recebe o próprio link;
- reabrir uma conta troca só a janela dela.

Verificado num Mac real (M1, macOS 27.3, Roblox 0.751.0.7511608), em 31/12/2026:

- compila só com as Command Line Tools, sem o Xcode, e o teste com o Roblox falso passa;
- login no site, **Jogar** e quatro contas abertas juntas, da madrugada (4h59) até umas 12h10, com trocas de servidor nas quatro;
- com quatro contas, o Mac de 8 GB fica no limite da memória e o jogo trava bastante;
- no hotspot do iPhone, **Jogar** dava erro 403 (três vezes em três, com uma conta). Corrigido com `mac/Rota.swift`: na mesma rede, a mesma conta entrou no jogo nas duas tentativas seguintes, e uma segunda conta entrou junto no mesmo servidor.

## Arquivos

| Arquivo | O que faz |
|---|---|
| `mac/Roblox.swift` | Copia, assina e abre o Roblox de cada conta; organiza as janelas |
| `mac/App.swift` | Interface (SwiftUI) e um navegador (WebKit) por conta |
| `mac/Rota.swift` | Faz o site sair para a internet pelo mesmo caminho do jogo |
| `mac/build.sh` | Gera `dist/Multiblox.app` |
| `mac/teste/testar.sh` | Teste automático com o Roblox falso |
| `.github/workflows/mac.yml` | Compila, testa e publica o `Multiblox-mac` a cada push na branch `mac` ou PR que mude o Mac (falta fazer rodar também na `main`) |

## Decisões

- **Uma cópia do Roblox por conta, com identificador próprio.** O macOS guarda o login pelo identificador do app; com um só, uma conta derruba a outra. Mudar o identificador obriga a refazer a assinatura da cópia.
- **A cópia é reaproveitada** até o Roblox original mudar. Assim a assinatura não muda e as permissões dadas no macOS continuam valendo.
- **Uma abertura por vez.** Depois de abrir, o app espera o Roblox criar o semáforo `/RobloxPlayerUniq` e o remove (até 15 s), antes de abrir a próxima conta.
- **Sem `@State` na interface.** No SDK 27 ele virou macro e só compila com o Xcode completo. O estado da tela fica no `Modelo`, com `@Published`.
- **O site e o jogo saem pelo mesmo endereço.** O site gera um tíquete de login e o jogo o entrega a `auth.roblox.com`. No hotspot, o WebKit saía por IPv4 e o jogo por IPv6 (NAT64), com endereços públicos diferentes, e o Roblox recusava o tíquete com 403. `Rota.swift` é um proxy local, só para `roblox.com`, que segue a ordem do `getaddrinfo`, a mesma que o jogo seguiu nos testes. Ele não decifra nada e não altera o jogo.
- **A chave do site fica com o app**, em `~/Library/Application Support/Multiblox/chave-do-site`. O WebKit a guardaria nas Chaves, e o macOS pediria a senha a cada compilação, repetindo o aviso se o usuário negasse. Usa um método não documentado do WebKit; se ele sumir, volta o aviso.
- **Cada conta tem um chaveiro próprio**, em `contas/<id>/casa/Library/Keychains/conta.keychain-db`, com senha aleatória guardada ao lado (`casa/senha`, só o usuário lê). O Roblox guarda nas Chaves um login compartilhado com o Studio (`https://www.roblox.com/:SharedROBLOSECURITYForStudio`); como todas as cópias pediam o mesmo item, o macOS pedia a senha a cada abertura. O macOS acha o chaveiro padrão pela variável `HOME`, então o app abre cada cópia com `open --env HOME=<casa>`. `Roblox`, `Logs`, `Application Support` e `Caches` são atalhos para as pastas reais. As Chaves do usuário não são tocadas, e as contas do Multiblox não compartilham login com o Studio.
- **O chaveiro é refeito junto com a cópia do Roblox**: a cópia nova tem outra assinatura, e o macOS pediria a senha do chaveiro feito pela antiga.
- **O aviso das Chaves não era a causa do 403**: contas entraram no jogo com o acesso negado.
- **As cópias dividem `~/Library/Roblox`**, inclusive o `appStorage.json`, que guarda o usuário da última conta. Por isso alguns pedidos, como o da lista de amigos, saem com o ID de outra conta e falham (400). O login não é afetado.
- Técnica conferida no código de [multi-roblox-macos](https://github.com/Insadem/multi-roblox-macos) e [rororo-mac](https://github.com/estevanhernandez-stack-ed/rororo-mac).

## Próximos passos no Mac

1. `sw_vers` (precisa ser macOS 14+) e conferir se existe `/Applications/Roblox.app`.
2. `xcode-select --install`, se faltar, e `./mac/build.sh`.
3. `open dist/Multiblox.app`. O login de cada conta é feito pelo usuário, no site.
4. Testar, nesta ordem:
   - [x] login no site dentro do app
   - [x] **Jogar** abre o Roblox e entra no jogo com a conta certa
   - [x] segunda conta abre sem fechar a primeira
   - [x] teleporte dentro do jogo com as contas abertas
   - [x] 20 minutos ou mais com as contas abertas, sem uma derrubar a outra
   - [x] **Jogar** com duas contas no hotspot, depois da correção do 403
   - [x] abrir sem o aviso das Chaves: duas contas juntas com o Roblox real, e uma delas reaberta
   - [x] cópia e chaveiro refeitos com o Roblox real (marcando a cópia como antiga): a conta entrou no jogo sem aviso das Chaves
   - [x] **Janelas lado a lado** com duas contas. O Roblox não aceita janela com menos de 800 de largura; numa tela de 1440, a segunda saía 80 da borda
   - [x] a janela é puxada para dentro da tela (as duas se sobrepõem 160 no meio). No macOS 27.3 a permissão fica em **Privacidade e Segurança > Ignorar Proteção do Sistema e dos Apps**, não em Acessibilidade. O app pede acesso só às cópias do Roblox (`AXTrustedCheckOptionTargetBundleIdentifier`), então basta **Escolher Apps**, sem liberar o Mac inteiro. A permissão continuou valendo depois de recompilar o app e de refazer uma das cópias
   - [x] **Remover conta**, com uma conta sem login: apagou só a pasta e os dados dela, sem seguir os atalhos da `casa`
   - [x] **Atualizar Roblox** avisa quando já está na versão mais recente. Antes, o botão só abria o Roblox original, e isso não atualizava: o Roblox só procura versão nova ao iniciar, e o ajudante da barra de menus o deixa sempre aberto em segundo plano. Agora o app compara a versão instalada com a que o Roblox publica e, se houver uma nova, abre o atualizador oficial (`RobloxPlayerInstaller.app`, dentro do Roblox)
   - [x] **Fechar todos os Roblox** (o original volta sozinho para o segundo plano, sem janela)
   - [x] o atualizador oficial roda e termina bem: reinstalou a 0.751.0.7511608 em 29 s, e as contas abriram depois
   - [ ] **Abrir este jogo em todas**
   - [ ] acompanhar o **Atualizar Roblox** quando sair uma versão nova: em 31/12/2026 não havia nenhuma
5. Manter o aviso de teste do `README.md` atualizado.

## Se der errado

- **O Roblox não abre:** rode `codesign --verify --deep --verbose=2` na cópia, em `~/Library/Application Support/Multiblox/contas/<id>/roblox/`.
- **A segunda conta fecha a primeira ou não abre:** o Roblox pode ter mudado o nome do semáforo.
- **Erro 403 ao clicar em Jogar:** no registro em `~/Library/Logs/Roblox`, veja o `ip:` da linha `authentication-ticket/redeem` e compare com o caminho do navegador (`nettop`). Se forem diferentes, o problema é a rota. VPN ou proxy no Mac pode causar o mesmo. Os registros contêm tíquetes de login: não os publique.
- **Abre, mas não entra no jogo:** pode ser versão antiga (use **Atualizar Roblox**) ou o Roblox recusando a cópia com assinatura refeita. No segundo caso, não tente burlar o anti-cheat: pare e avise o usuário.
