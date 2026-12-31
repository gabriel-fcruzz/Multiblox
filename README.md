# Multiblox

App pessoal para Windows 10/11 (64 bits) que abre várias instâncias do Roblox com contas diferentes.

> Ainda não testado no Windows com o Roblox real. No Linux foram verificados a compilação, a interface e a criação das travas.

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

## Riscos

O Roblox pode mudar o mecanismo ou punir o uso de várias instâncias, e alguns jogos proíbem contas alternativas. Use por sua conta e risco.
