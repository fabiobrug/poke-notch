# Instalar o PokeNotch no Mac (guia completo)

Este guia cobre tudo que costuma travar na instalação, passo a passo. Os nomes de menu aparecem como no macOS em português, com o nome em inglês entre parênteses. As telas do próprio PokeNotch estão em inglês.

**Índice**

1. [Baixar e instalar](#1-baixar-e-instalar)
2. ["A Apple não pôde verificar se o PokeNotch está livre de malware"](#2-a-apple-não-pôde-verificar-se-o-pokenotch-está-livre-de-malware)
3. [Onde fica o app depois de aberto](#3-onde-fica-o-app-depois-de-aberto)
4. [Fazer a digitação dar EXP](#4-fazer-a-digitação-dar-exp)
5. [Fazer os commits do GitHub darem EXP](#5-fazer-os-commits-do-github-darem-exp)
6. [O PokéDock e o Dock do macOS](#6-o-pokédock-e-o-dock-do-macos)
7. [O notch com "Mais Espaço" e outras resoluções](#7-o-notch-com-mais-espaço-e-outras-resoluções)
8. [Atualizar sem perder nada](#8-atualizar-sem-perder-nada)
9. [Desinstalar](#9-desinstalar)
10. [Ainda com problema?](#10-ainda-com-problema)

---

## 1. Baixar e instalar

**Precisa de:** macOS 26.3 ou mais novo, em Mac com Apple Silicon ou Intel. Em Mac sem notch (ou em monitor externo), o app desenha uma barrinha com formato de notch no topo da tela.

1. Baixe o **[PokeNotch.dmg](https://github.com/kizzcross/poke-notch/releases/latest/download/PokeNotch.dmg)**. O link é sempre da versão mais nova.
2. Abra o arquivo baixado. Aparece uma janela com o **PokeNotch** à esquerda e a pasta **Aplicativos** (*Applications*) à direita.
3. **Arraste o PokeNotch até a pasta Aplicativos.**
4. Abra o PokeNotch pela pasta Aplicativos, pelo Launchpad ou pelo Spotlight (⌘ Espaço, digite "PokeNotch").

Na primeira vez, o macOS vai reclamar. Isso é esperado; veja o próximo passo.

## 2. "A Apple não pôde verificar se o PokeNotch está livre de malware"

### Por que aparece

**Não é vírus.** O macOS mostra esse aviso pra **todo app que não foi "notarizado" pela Apple**. Notarizar é mandar o app pra Apple escanear e receber um selo, e isso exige uma conta paga de desenvolvedor (US$ 99 por ano), que o PokeNotch não tem. Sem o selo, a Apple simplesmente nunca escaneou o app, e o aviso diz exatamente isso: ela *não conseguiu verificar*.

De qualquer forma, o código é aberto: **[está tudo aqui no GitHub](https://github.com/kizzcross/poke-notch)**, e o `.dmg` é montado pelo próprio GitHub a partir desse código ([o processo de build é este](../.github/workflows/release.yml)). Dá uma olhada e tire suas próprias conclusões.

### Como liberar (uma vez só)

1. No aviso, clique em **OK** (*Done*). **Não** clique em "Mover para o Lixo".
2. Abra **Ajustes do Sistema** (*System Settings*): menu Apple  ▸ Ajustes do Sistema.
3. Na barra lateral, clique em **Privacidade e Segurança** (*Privacy & Security*).
4. Role até o fim, na parte **Segurança** (*Security*). Lá aparece: *"O PokeNotch" foi bloqueado para proteger o Mac.*
5. Clique em **Abrir Mesmo Assim** (*Open Anyway*) e confirme com a senha do Mac ou o Touch ID.
6. Abra o PokeNotch de novo. Vai aparecer um último aviso: clique em **Abrir Mesmo Assim** outra vez.

Pronto. Daqui pra frente ele abre normalmente.

> **"Clique com o botão direito ▸ Abrir" não funciona mais** a partir do macOS 15. O caminho é o de cima.
>
> **O botão "Abrir Mesmo Assim" não aparece?** Ele só aparece por cerca de uma hora depois que você tentou abrir o app. Tente abrir o PokeNotch de novo e volte em Privacidade e Segurança.

### Se o macOS disser que o app "está danificado"

Às vezes, principalmente depois de baixar por alguns navegadores, o aviso é *"O PokeNotch está danificado e não pode ser aberto"*. O app não está danificado: é a mesma trava, só que mais rígida. Resolva pelo Terminal:

1. Abra o **Terminal** (Spotlight ▸ "Terminal").
2. Cole este comando e aperte Enter:

   ```bash
   xattr -dr com.apple.quarantine /Applications/PokeNotch.app
   ```

3. Abra o PokeNotch de novo.

### Depois de atualizar à mão

Cada versão que você baixa à mão é um app "novo" pro macOS, então ele pode pedir a liberação de novo na primeira abertura. É só repetir os passos acima. As atualizações que o próprio PokeNotch instala não precisam disso.

## 3. Onde fica o app depois de aberto

- O PokeNotch **não aparece no Dock**. Ele vive no **notch** (passe o mouse no notch pra abrir) e num **ícone de Poké Ball na barra de menus**, no canto de cima à direita.
- Pelo ícone da barra de menus você abre os **Settings** (⌘ ,), mostra ou esconde o notch, e sai do app (**Quit PokeNotch**).
- Na primeira vez, o notch abre sozinho pra você escolher seu **Pokémon inicial**.
- Pra ele abrir sozinho quando o Mac liga: **Settings ▸ General ▸ Launch at Login**.

## 4. Fazer a digitação dar EXP

O PokeNotch conta **quantas** teclas você aperta, **nunca quais**. Pra contar, o macOS exige uma permissão:

1. Clique no ícone da Poké Ball na barra de menus ▸ **Settings**.
2. Abra **Productivity** e ligue **Keyboard XP**.
3. O macOS mostra um ou dois avisos: um pra *receber digitação de qualquer app* (**Monitoramento de Entrada**) e outro pra *controlar este computador* (**Acessibilidade**). Clique em **Abrir Ajustes do Sistema** em cada um.
   - Se os avisos não aparecerem, use os botões **Open Input Monitoring** e **Open Accessibility** ali mesmo no PokeNotch.
4. Em **Ajustes do Sistema ▸ Privacidade e Segurança**:
   - em **Monitoramento de Entrada** (*Input Monitoring*), ligue o **PokeNotch**;
   - em **Acessibilidade** (*Accessibility*), ligue o **PokeNotch** se ele estiver na lista.
   - Se o PokeNotch não estiver na lista, clique no **+**, escolha ele na pasta Aplicativos e ligue.
5. Volte no PokeNotch e clique em **Start**. Deve aparecer **"Counting your keystrokes"**.
6. Se não aparecer, saia do PokeNotch (barra de menus ▸ Quit PokeNotch) e abra de novo.

**Ao atualizar da 2.0.0 ou de uma versão mais antiga**, o macOS esquece a permissão uma última vez. Da 2.0.1 em diante, toda versão tem a mesma assinatura, e o macOS deve manter a permissão. Se a digitação parar de contar, o PokeNotch avisa no notch e no menu dele: em Monitoramento de Entrada (e em Acessibilidade), **desligue e ligue o PokeNotch**. Se não resolver, remova ele da lista com o **−** e adicione de novo com o **+**.

## 5. Fazer os commits do GitHub darem EXP

### Conectar

1. Barra de menus ▸ **Settings ▸ GitHub** ▸ **Create token**. O GitHub abre já com um token **clássico** chamado PokeNotch e a permissão **repo** marcada.
2. Escolha uma validade, clique em **Generate token** no fim da página e **copie** o token.
3. Cole no PokeNotch e clique em **Connect**. O token fica guardado nas Chaves (*Keychain*) do seu Mac.

### Se um commit não contar

O PokeNotch conta commits de **qualquer branch**, não só da `main`. Merges não contam, e o mesmo trabalho nunca conta duas vezes (rebase, amend ou squash). Um commit só conta se:

- **Foi enviado com `git push`.** Commit que só existe no seu Mac não conta.
- **Foi feito com um e-mail que está na sua conta do GitHub.** Esse é o motivo mais comum. Confira com `git config user.email` no Terminal e veja se esse e-mail está em **GitHub ▸ Settings ▸ Emails**. Se não estiver, adicione lá (os commits já feitos passam a contar) ou troque o e-mail do git:

  ```bash
  git config --global user.email "seu-email-do-github@exemplo.com"
  ```

  Dica: abra o commit no site do GitHub. Se aparecer só o nome, sem a foto da sua conta, o problema é o e-mail.
- **Em repositório privado, o token tem a permissão `repo`.** Use token **clássico**: o "fine-grained" só enxerga os repositórios de um dono (ou a sua conta, ou a empresa).
- **Em repositório de empresa (organização) com SSO, o token foi autorizado pra ela.** Em **GitHub ▸ Settings ▸ Developer settings ▸ Personal access tokens ▸ Tokens (classic)**, clique em **Configure SSO** ao lado do token e autorize a organização.
- **O macOS deixou o PokeNotch ler o token.** Depois de uma atualização, ele pode bloquear. Se **Settings ▸ GitHub** avisar isso, clique em **Try Again**, digite a senha do Mac e escolha **Sempre Permitir**. Seu token continua lá.
- **Já deu tempo.** O GitHub pode levar alguns minutos pra mostrar um commit novo. O PokeNotch confere a cada 10 minutos; o botão **Sync Now** confere na hora.

**O jeito mais fácil:** em **Settings ▸ GitHub**, clique em **Check my last commit**. O PokeNotch olha seu último push no GitHub e diz qual desses é o motivo, ou confirma que o commit conta.

## 6. O PokéDock e o Dock do macOS

O PokeNotch tem seu próprio Dock, o **PokéDock**. Na primeira vez, ele pergunta se você quer **esconder o Dock do macOS**.

- Pra devolver o Dock do macOS: barra de menus ▸ **Restore macOS Dock**.
- **Sair do PokeNotch** (Quit PokeNotch) também devolve o Dock do macOS exatamente como era.
- Pra desligar o PokéDock: barra de menus ▸ desmarque **Show PokéDock**.
- O PokéDock aparece em **todas as telas**. Pra mudar: barra de menus ▸ **Customize PokéDock…** ▸ **Dock** ▸ **Screens**.

### O Dock do macOS sumiu e o PokeNotch não está aberto

Isso pode acontecer se o app fechou de repente ou foi apagado sem sair antes. Pra esconder o Dock, o PokeNotch liga a ocultação automática com um atraso enorme. Por isso, ligar e desligar "Ocultar e mostrar o Dock automaticamente" em Ajustes **não** resolve. Cole isto no **Terminal**:

```bash
defaults delete com.apple.dock autohide-delay; defaults write com.apple.dock autohide -bool false; killall Dock
```

O Dock volta na hora.

## 7. O notch com "Mais Espaço" e outras resoluções

Desde a versão **1.3.4**, o PokeNotch mede o notch de verdade da sua tela. Funciona em qualquer escala de **Ajustes do Sistema ▸ Telas** (*Displays*): Padrão, Mais Espaço, Texto Maior ou resolução personalizada. Ele também se ajusta sozinho se você trocar a resolução com o app aberto.

Se o notch do PokeNotch parecer deslocado ou com ícones "escondidos" embaixo do notch físico, confira se você está na versão mais nova (Settings ▸ About).

## 8. Atualizar sem perder nada

Seu jogo **não fica dentro do app**. Ele fica em `~/Library/Application Support/PokeNotch`, então trocar o app não mexe nos seus Pokémon, insígnias e progresso.

A atualização que dá nível aos Pokémon selvagens mantém o nível dos Pokémon que você já tem. Um selvagem que ainda está esperando no notch ganha um nível quando aparecer.

**A partir da versão depois da 1.3.7, o PokeNotch se atualiza sozinho.** Uma vez por dia ele vê se tem versão nova. Quando tem, a caixa de texto do notch avisa: clique nela (ou em **barra de menus ▸ Update to PokeNotch…**) e depois em **Install Update** (*Instalar Atualização*). Nada é instalado sem o seu clique, e o macOS não pede pra liberar o app de novo. Pra desligar: **Settings ▸ About**.

Se você está na 1.3.7 ou mais antiga, atualize à mão uma última vez:

1. *(Opcional, pra ficar tranquilo)* **Settings ▸ Productivity ▸ Export Save…** salva todo o jogo num arquivo `.pokenotch`.
2. Saia do PokeNotch: barra de menus ▸ **Quit PokeNotch**.
3. Baixe o **[PokeNotch.dmg](https://github.com/kizzcross/poke-notch/releases/latest/download/PokeNotch.dmg)** novo, abra, arraste o PokeNotch pra **Aplicativos** e clique em **Substituir** (*Replace*).
4. Abra. Se o macOS reclamar, libere de novo (seção 2).

Desde a 1.3.1, a primeira abertura de cada versão nova grava sozinha um **backup** do jogo. Depois da 1.4.0, o PokeNotch também guarda uma cópia de cada um dos últimos 7 dias. Os backups ficam em **Settings ▸ Productivity ▸ Show Backups**, e o **Import Save…** restaura qualquer um.

**Quer começar do zero?** **Settings ▸ Productivity ▸ Start a new game…** guarda o jogo atual nos backups e deixa você escolher um inicial novo. As configurações, as notas e o PokéDock continuam. Na 1.4.0 ou mais antiga, o botão se chama **Reset account…** e não guarda cópia: use o **Export Save…** antes.

Se a digitação parar de dar EXP depois de atualizar, desligue e ligue o PokeNotch em **Privacidade e Segurança ▸ Monitoramento de Entrada**.

> **Não use apps de "desinstalação"** (AppCleaner e parecidos) pra tirar a versão antiga: eles apagam também a pasta do save. Arrastar o app novo por cima do antigo é tudo que precisa.

## 9. Desinstalar

1. Saia do PokeNotch (barra de menus ▸ **Quit PokeNotch**). Isso devolve o Dock do macOS.
2. Se conectou o GitHub: antes de sair, em **Settings ▸ GitHub**, clique em **Disconnect** (apaga o token das Chaves).
3. Apague o **PokeNotch** da pasta Aplicativos.
4. *(Opcional)* Pra apagar também o jogo salvo, apague a pasta `~/Library/Application Support/PokeNotch`. No Finder: menu **Ir ▸ Ir para a Pasta…** e cole o caminho.
5. *(Opcional)* Em **Privacidade e Segurança ▸ Monitoramento de Entrada** e **Acessibilidade**, remova o PokeNotch com o **−**.

## 10. Ainda com problema?

**O notch sumiu ou não abre?** Em **Settings ▸ General ▸ Something Not Working?** tem dois botões que não mexem no seu jogo: **Restart PokeNotch** fecha o app e abre de novo, e **Reset Settings to Default** volta os ajustes do notch ao padrão. O save, o PokéDock, o token do GitHub, o Launch at Login e as permissões do macOS continuam como estão. Até a versão 2.0.2, a chave **Show PokeNotch** funcionava ao contrário: se você mexeu nela, deixe ligada, saia do PokeNotch (barra de menus ▸ **Quit PokeNotch**) e abra de novo.

Abra uma issue em **[github.com/kizzcross/poke-notch/issues](https://github.com/kizzcross/poke-notch/issues)** contando o que aconteceu, a versão do macOS e a do PokeNotch (Settings ▸ About). Um print ou uma foto da tela ajuda muito.
