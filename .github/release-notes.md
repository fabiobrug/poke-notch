## Install

1. Download **PokeNotch.dmg** from the Assets below.
2. Open it and drag **PokeNotch** into **Applications**.
3. Open PokeNotch from Applications.

Needs macOS 26.3 or later, on Apple Silicon or Intel. Macs without a notch get a notch-shaped bar.

### "Apple could not verify PokeNotch"

PokeNotch isn't notarized by Apple yet, so macOS blocks the first launch. To allow it once:

1. Click **Done** on the warning.
2. Open **System Settings ▸ Privacy & Security**, scroll down, and click **Open Anyway** next to PokeNotch.
3. Confirm with your password or Touch ID. After that it opens normally.

Or run this in Terminal:

```bash
xattr -dr com.apple.quarantine /Applications/PokeNotch.app
```

### Updating

Quit PokeNotch and drag the new version over the old one in Applications. Your save stays in `~/Library/Application Support/PokeNotch`.

If typing stops earning EXP after an update, turn PokeNotch off and on again in **System Settings ▸ Privacy & Security ▸ Input Monitoring**.
