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

1. *(Optional)* **Settings ▸ Productivity ▸ Export Save…** saves a copy of your game.
2. Quit PokeNotch (menu bar icon ▸ **Quit PokeNotch**).
3. Drag the new **PokeNotch** into **Applications** and click **Replace**.
4. Open it. If macOS blocks it, use **Open Anyway** again, as on the first install.

From 1.3.1 on, the first launch of a new version also backs up your game on its own (**Settings ▸ Productivity ▸ Show Backups**; **Import Save…** restores it).

If typing stops earning EXP after an update, turn PokeNotch off and on again in **System Settings ▸ Privacy & Security ▸ Input Monitoring**. Don't remove the old version with an "uninstaller" app: those delete your save too.
