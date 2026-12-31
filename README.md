# Multiblox

App pessoal que abre várias instâncias do Roblox com contas diferentes, no Windows 10/11 (64 bits) e no [Mac](#mac).

> Windows: testado com o Roblox real. Mac: testado com quatro contas; ainda falta testar uma atualização real do Roblox.

## Como usar

1. Feche os jogos abertos e abra o `MultiRoblox.exe`. Se o Roblox ficar escondido na bandeja, o app o encerra.
2. Espere aparecer "Multi-instância ativa".
3. Clique em **Adicionar conta**, faça login no site do Roblox e clique em **Jogar**.
4. Repita com outra conta. Deixe o app aberto enquanto joga.

## Como funciona

- **Várias instâncias:** o app ocupa os nomes `ROBLOX_singletonEvent` e `ROBLOX_singletonMutex` antes do Roblox, que os usa para detectar outro cliente aberto. O processo do Roblox não é modificado.
- **Teleportes (erro 773):** o app mantém o `RobloxCookies.dat` aberto com acesso exclusivo, sem ler o conteúdo, para um cliente não sobrescrever o login do outro.
- **Contas:** cada conta tem um navegador WebView2 com pasta de dados própria. O app não lê senhas nem cookies.

Os logins ficam em `%LocalAppData%\MultiRoblox`. Não compartilhe essa pasta.

## Compilar

Requer o [.NET SDK](https://dotnet.microsoft.com/download) 8 ou mais novo:

```
dotnet build -c Release -o dist
```

O resultado fica em `dist\MultiRoblox.exe`; mantenha os arquivos que estão ao lado dele. O app usa o .NET Framework 4.8 e o WebView2 Runtime, que normalmente já vêm no Windows.

## Mac

Requer macOS 14 ou mais novo e o Roblox instalado em `/Applications`.

1. Baixe `Multiblox-mac` na página da última execução do workflow **Mac** (aba Actions) e extraia o `Multiblox.app`.
2. O app não é notarizado pela Apple. Se o macOS bloquear, vá em Ajustes do Sistema > Privacidade e Segurança e clique em **Abrir Mesmo Assim**.
3. Clique em **Adicionar conta**, faça login no site do Roblox e clique em **Jogar**. Repita com outra conta.

Para compilar no próprio Mac: `xcode-select --install` e depois `./mac/build.sh`. O resultado fica em `dist/Multiblox.app`.

Como funciona, e o que muda em relação ao Windows:

- **Cópia por conta:** o macOS separa o login pelo identificador do app. Por isso cada conta usa uma cópia do Roblox com identificador próprio e assinatura refeita. O Roblox original não é alterado, mas a cópia perde a assinatura oficial.
- **Várias instâncias:** antes de cada abertura, o app remove o semáforo `/RobloxPlayerUniq`, usado para detectar outro cliente.
- **Senha das Chaves:** o Multiblox dá a cada conta um chaveiro próprio, então o macOS não deve pedir senha ao abrir o jogo. Se aparecer um aviso de que "Roblox - (conta)" quer usar `SharedROBLOSECURITYForStudio`, clique em **Negar**, sem digitar a senha: o login do jogo vem do site.
- **Erro 403 ao jogar:** acontece quando o site e o jogo saem para a internet por endereços diferentes, como no hotspot do iPhone. O app faz os dois usarem o mesmo caminho. Se o erro aparecer, tente de novo e desligue a VPN, se houver.
- **Janelas lado a lado:** precisa da sua permissão para mover as janelas do Roblox. No macOS 27.3 ou mais novo, vá em Ajustes do Sistema > Privacidade e Segurança > **Ignorar Proteção do Sistema e dos Apps**, clique em **+**, escolha o Multiblox e depois **Escolher Apps**, com cada "Roblox - (conta)". Não precisa liberar o Mac inteiro. As cópias ficam em `~/Library/Application Support/Multiblox/contas`. Nas versões anteriores, a tela se chama **Acessibilidade**.
- **Memória:** cada conta é um Roblox completo. Num Mac de 8 GB, quatro contas travam bastante.
- **Atualizações:** se o jogo pedir atualização, clique em **Atualizar Roblox**. Se houver versão nova, o atualizador do próprio Roblox abre; espere terminar e feche. As cópias são refeitas na próxima abertura.

Os logins ficam nos dados do macOS para o Multiblox e para cada cópia; **Remover conta** apaga os daquela conta.

## Riscos

O Roblox pode mudar o mecanismo ou punir o uso de várias instâncias, e alguns jogos proíbem contas alternativas. Use por sua conta e risco.
