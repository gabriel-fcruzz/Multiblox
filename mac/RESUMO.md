# Resumo: Multiblox para Mac

Para continuar o trabalho numa sessão local no Mac. Escrito em 31/12/2026.

## Situação

- **Windows** (`Program.cs`): pronto e testado pelo dono do projeto com o Roblox real. A última versão está na `main`, com a correção do Roblox escondido na bandeja (PR #2, commit `0da2f8d`). Não mexer.
- **Mac** (pasta `mac/`, branch `mac`): primeira versão escrita. **Nunca rodou com o Roblox real.**

Verificado num Mac do GitHub Actions, com um Roblox falso:

- compila para Apple Silicon e Intel, e o app abre;
- duas contas ficam abertas juntas, cada uma recebe o próprio link;
- reabrir uma conta troca só a janela dela.

## Arquivos

| Arquivo | O que faz |
|---|---|
| `mac/Roblox.swift` | Copia, assina e abre o Roblox de cada conta; organiza as janelas |
| `mac/App.swift` | Interface (SwiftUI) e um navegador (WebKit) por conta |
| `mac/build.sh` | Gera `dist/Multiblox.app` |
| `mac/teste/testar.sh` | Teste automático com o Roblox falso |
| `.github/workflows/mac.yml` | Compila, testa e publica o `Multiblox-mac` a cada push |

## Decisões

- **Uma cópia do Roblox por conta, com identificador próprio.** O macOS guarda o login pelo identificador do app; com um só, uma conta derruba a outra. Mudar o identificador obriga a refazer a assinatura da cópia.
- **A cópia é reaproveitada** até o Roblox original mudar. Assim a assinatura não muda e as permissões dadas no macOS continuam valendo.
- **Uma abertura por vez.** Depois de abrir, o app espera o Roblox criar o semáforo `/RobloxPlayerUniq` e o remove (até 15 s), antes de abrir a próxima conta.
- **Nada é alterado nas Chaves do usuário.** Se o macOS pedir a senha, dá para negar.
- Técnica conferida no código de [multi-roblox-macos](https://github.com/Insadem/multi-roblox-macos) e [rororo-mac](https://github.com/estevanhernandez-stack-ed/rororo-mac).

## Próximos passos no Mac

1. `sw_vers` (precisa ser macOS 14+) e conferir se existe `/Applications/Roblox.app`.
2. `xcode-select --install`, se faltar, e `./mac/build.sh`.
3. `open dist/Multiblox.app`. O login de cada conta é feito pelo usuário, no site.
4. Testar, nesta ordem:
   - [ ] login no site dentro do app
   - [ ] **Jogar** abre o Roblox e entra no jogo com a conta certa
   - [ ] segunda conta abre sem fechar a primeira
   - [ ] teleporte dentro do jogo com as duas abertas
   - [ ] 20 minutos ou mais com as duas abertas, sem uma derrubar a outra
   - [ ] **Janelas lado a lado** (pede permissão de Acessibilidade)
   - [ ] **Atualizar Roblox** e **Remover conta**
5. Atualizar o aviso de teste do `README.md` com o resultado.

## Se der errado

- **O Roblox não abre:** rode `codesign --verify --deep --verbose=2` na cópia, em `~/Library/Application Support/Multiblox/contas/<id>/roblox/`.
- **A segunda conta fecha a primeira ou não abre:** o Roblox pode ter mudado o nome do semáforo.
- **Abre, mas não entra no jogo:** pode ser versão antiga (use **Atualizar Roblox**) ou o Roblox recusando a cópia com assinatura refeita. No segundo caso, não tente burlar o anti-cheat: pare e avise o usuário.
