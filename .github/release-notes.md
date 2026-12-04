> ⚠️ **On first launch, macOS says it "could not verify PokeNotch is free of malware."** It isn't malware: PokeNotch just isn't notarized by Apple, which needs a paid developer account. Click **Done**, then **System Settings ▸ Privacy & Security ▸ Open Anyway**. The full steps are below.
> Either way, the code is open: [every line is in this repository](https://github.com/kizzcross/poke-notch), and this `.dmg` was built by GitHub Actions from it. Read it and draw your own conclusions.
>
> 🇧🇷 **O macOS vai dizer que não conseguiu verificar se o PokeNotch está livre de malware.** Não é vírus: o app só não é notarizado pela Apple (isso exige uma conta paga de desenvolvedor). Clique em **OK** e depois vá em **Ajustes do Sistema ▸ Privacidade e Segurança ▸ Abrir Mesmo Assim**.
> De qualquer forma, o código é aberto: [tá tudo aqui no GitHub](https://github.com/kizzcross/poke-notch), e este `.dmg` foi montado pelo próprio GitHub a partir dele. Dá uma olhada e tire suas próprias conclusões.
>
> 🇧🇷 **[Guia completo de instalação em português](https://github.com/kizzcross/poke-notch/blob/main/docs/INSTALL-pt-BR.md)**: liberar o app, digitação, GitHub, Dock do macOS, atualizar sem perder o save.

## Install

1. Download **PokeNotch.dmg** from the Assets below.
2. Open it and drag **PokeNotch** into **Applications**.
3. Open PokeNotch from Applications.

Needs macOS 26.3 or later, on Apple Silicon or Intel. Macs without a notch get a notch-shaped bar.

### "Apple could not verify PokeNotch is free of malware"

It's not a virus: macOS shows this for every app that isn't notarized by Apple (that needs a paid developer account PokeNotch doesn't have yet). Allow it once:

1. Click **Done** on the warning, not *Move to Trash*.
2. Open **System Settings ▸ Privacy & Security** (*Ajustes do Sistema ▸ Privacidade e Segurança*), scroll down, and click **Open Anyway** (*Abrir Mesmo Assim*) next to PokeNotch.
3. Confirm with your password or Touch ID, open PokeNotch again, and click **Open Anyway**.

If it says the app is **damaged**, or you prefer Terminal, run this once:

```bash
xattr -dr com.apple.quarantine /Applications/PokeNotch.app
```

### Let typing earn EXP

Menu bar icon ▸ **Settings ▸ Productivity**, turn on **Keyboard XP**. Then turn **PokeNotch** on in **System Settings ▸ Privacy & Security ▸ Input Monitoring** (*Monitoramento de Entrada*), and under **Accessibility** if macOS asks, and click **Start**. PokeNotch counts keys, never what you type.

### Updating (your save is kept)

Your game lives in `~/Library/Application Support/PokeNotch`, not inside the app, so updating never touches it.

**Already on a version newer than 1.3.7?** Click the line in the notch that says a new version is out, then **Install Update**. That's all.

🇧🇷 **Já está numa versão depois da 1.3.7?** Clique no aviso de versão nova no notch e depois em **Install Update**. É só isso.

On 1.3.7 or older, do it by hand one last time:

1. *(Optional)* **Settings ▸ Productivity ▸ Export Save…** saves a copy of your game.
2. Quit PokeNotch (menu bar icon ▸ **Quit PokeNotch**).
3. Drag the new **PokeNotch** into **Applications** and click **Replace**.
4. Open it. If macOS blocks it, use **Open Anyway** again, as on the first install.

From 1.3.1 on, the first launch of a new version also backs up your game on its own (**Settings ▸ Productivity ▸ Show Backups**; **Import Save…** restores it).

**Updating from 2.0.0 or older:** typing stops earning EXP until you allow it one last time. Turn PokeNotch off and on again in **System Settings ▸ Privacy & Security ▸ Input Monitoring** (and **Accessibility**, if it's listed). Later updates should keep it.

🇧🇷 **Atualizando da 2.0.0 ou de uma versão mais antiga:** a digitação para de contar até você liberar uma última vez. Desligue e ligue o PokeNotch em **Ajustes do Sistema ▸ Privacidade e Segurança ▸ Monitoramento de Entrada** (e em **Acessibilidade**, se ele estiver lá). As próximas atualizações devem manter a permissão.

 Don't remove the old version with an "uninstaller" app: those delete your save too.

### Something not working?

- **Nothing shows up after opening it:** PokeNotch has no Dock icon. Look for the Poké Ball in the menu bar, top right.
- **The notch disappeared, or it won't open:** **Settings ▸ General ▸ Something Not Working?** has **Restart PokeNotch** and **Reset Settings to Default**. Neither touches your game, the PokéDock or the macOS permissions. On 2.0.2 or older, the **Show PokeNotch** switch worked backwards: leave it on, quit PokeNotch and open it again.
- **The macOS Dock is gone:** menu bar icon ▸ **Restore macOS Dock**, or quit PokeNotch. If PokeNotch crashed or was deleted while it hid the Dock, run this in Terminal:

  ```bash
  defaults delete com.apple.dock autohide-delay; defaults write com.apple.dock autohide -bool false; killall Dock
  ```
- **Commits don't earn EXP:** **Settings ▸ GitHub ▸ Check my last commit** tells you why.
- **macOS blocked your GitHub token** (it can happen after an update): **Settings ▸ GitHub ▸ Try Again**, type your Mac's password and choose **Always Allow** (*Sempre Permitir*).
- Everything else: [Troubleshooting](https://github.com/kizzcross/poke-notch#troubleshooting) · [guia em português](https://github.com/kizzcross/poke-notch/blob/main/docs/INSTALL-pt-BR.md) · [open an issue](https://github.com/kizzcross/poke-notch/issues)
