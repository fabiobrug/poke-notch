# Releasing PokeNotch

Releases are built by GitHub Actions ([`.github/workflows/release.yml`](../.github/workflows/release.yml)) and published on the [Releases page](https://github.com/kizzcross/poke-notch/releases) with four files:

| File | What it is |
| --- | --- |
| `PokeNotch.dmg` | Disk image: open it, drag PokeNotch into Applications. This is what the README links to. |
| `PokeNotch.zip` | The same app, zipped. |
| `SHA256SUMS.txt` | Checksums of both. |
| `appcast.xml` | Tells installed copies there's a new version (see [Automatic updates](#automatic-updates)). |

The names never carry the version, so this link always downloads the newest release:

```
https://github.com/kizzcross/poke-notch/releases/latest/download/PokeNotch.dmg
```

> The repository is public, so anyone with the link can download a release (no GitHub account needed).

## Cut a release

**From GitHub:** Actions → **Release** → **Run workflow**, pick the branch (normally `main`) and type a version such as `1.2.0`. The workflow tags that commit as `v1.2.0`, builds the app and publishes the release.

**From the terminal:**

```bash
git tag v1.2.0
git push origin v1.2.0
```

- The version in the tag becomes the app's version (`CFBundleShortVersionString`); the workflow run number becomes the build number.
- A tag with a suffix, such as `v1.3.0-beta.1`, is published as a **pre-release** and builds as 1.3.0. "Latest" downloads skip pre-releases.
- The release notes are [`.github/release-notes.md`](../.github/release-notes.md) (install steps) followed by GitHub's generated list of changes. Edit them on GitHub after publishing if you want to add highlights.
- Running the workflow again for a version that already exists replaces its files.

### Old NotchLand tags

This clone also has the `v1.0.0` and `v1.1.0` tags from the upstream NotchLand repo. They're local only (not on `origin`). Pick a different version for PokeNotch, or delete them locally first with `git tag -d v1.0.0 v1.1.0`, otherwise `git tag` refuses the name and `git fetch` complains about clobbering.

## Build the files locally

```bash
scripts/make-dmg.sh                    # → build/release/PokeNotch.dmg, .zip, SHA256SUMS.txt
VERSION=1.2.0 scripts/make-dmg.sh      # same, with a version number
```

The app is universal (Apple Silicon + Intel). It's signed with your self-signed `PokeNotch Dev` certificate when it's in the keychain (`scripts/make-dev-cert.sh`), otherwise ad-hoc. The release workflow signs with the release certificate (below).

## Signing and Gatekeeper

There's no Apple Developer ID yet, so the app isn't notarized. On first open macOS says it can't verify PokeNotch; users allow it once in **System Settings ▸ Privacy & Security ▸ Open Anyway**. The release notes walk them through it.

From 2.0.1 on, every release is signed with the same self-signed certificate, so to macOS each version is the same app and **Input Monitoring** survives an update. `scripts/setup-signing.sh` creates and stores it; running it again changes nothing.

| Where | What |
| --- | --- |
| This Mac's login Keychain, `PokeNotch Release` | The certificate and its private key. Bring them along when you change Macs. |
| GitHub secrets `RELEASE_CERT_P12` and `RELEASE_CERT_PASSWORD` | A copy for the release workflow. |
| `scripts/release-cert-sha1.txt` | Its fingerprint. Not a secret. The release stops if the app isn't signed with it. |

Don't replace it: a new certificate makes everyone allow typing once more. It doesn't help the Keychain, which still asks for the Mac's password when a new version reads the GitHub token.

To drop both warnings later:

1. Join the Apple Developer Program and create a **Developer ID Application** certificate.
2. Store it (as a base64 `.p12`) and an app-specific password in repository secrets, import it into a temporary keychain in the workflow, and pass its name as `POKENOTCH_SIGN_IDENTITY`.
3. Sign with `--options runtime --timestamp` (hardened runtime), then run `xcrun notarytool submit --wait` and `xcrun stapler staple` on the `.dmg`.

## Automatic updates

Every release also carries `appcast.xml`. Installed copies read it once a day from:

```
https://github.com/kizzcross/poke-notch/releases/latest/download/appcast.xml
```

There's no server of ours: it's one public file on GitHub Releases, read by [Sparkle](https://sparkle-project.org). A newer version shows as a line in the notch and in the menu bar, and installs only when the user clicks.

- **Only release builds update.** The workflow sets `POKENOTCH_UPDATES=1`, and `scripts/make-dmg.sh` then adds the feed and the public key to that build. A build from source (`scripts/dev-run.sh`) has neither, so it never replaces itself.
- **Every update is signed.** `scripts/make-appcast.sh` signs `PokeNotch.zip` with the `SPARKLE_PRIVATE_KEY` repository secret and checks the signature against `scripts/update-public-key.txt`. If they don't match, the release stops.
- **Pre-releases** aren't offered: "latest" skips them.

### The key

`scripts/setup-updates.sh` creates it and stores it, with nothing to copy or paste. It has already been run; running it again changes nothing.

| Where | What |
| --- | --- |
| This Mac's Keychain, account `pokenotch` | The private key. Bring it along when you change Macs. |
| GitHub secret `SPARKLE_PRIVATE_KEY` | A copy that only the release workflow can use. |
| `scripts/update-public-key.txt` | The public key. Not a secret. |

If every copy of the private key is lost, everyone has to install the next version by hand once. Don't replace it otherwise: installed copies only trust the key they came with.

A fork needs its own: delete `scripts/update-public-key.txt`, then run `POKENOTCH_REPO=you/your-fork scripts/setup-updates.sh`.
