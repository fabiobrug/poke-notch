# Releasing PokeNotch

Releases are built by GitHub Actions ([`.github/workflows/release.yml`](../.github/workflows/release.yml)) and published on the [Releases page](https://github.com/kizzcross/poke-notch/releases) with three files:

| File | What it is |
| --- | --- |
| `PokeNotch.dmg` | Disk image: open it, drag PokeNotch into Applications. This is what the README links to. |
| `PokeNotch.zip` | The same app, zipped. |
| `SHA256SUMS.txt` | Checksums of both. |

The names never carry the version, so this link always downloads the newest release:

```
https://github.com/kizzcross/poke-notch/releases/latest/download/PokeNotch.dmg
```

> The link only works for people who can see the repository. While `kizzcross/poke-notch` is private, only you and collaborators can download releases.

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

The app is universal (Apple Silicon + Intel). It's signed with your self-signed `PokeNotch Dev` certificate when it's in the keychain (`scripts/make-dev-cert.sh`), otherwise ad-hoc. CI always signs ad-hoc.

## Signing and Gatekeeper

There's no Apple Developer ID yet, so the app isn't notarized. On first open macOS says it can't verify PokeNotch; users allow it once in **System Settings ▸ Privacy & Security ▸ Open Anyway**. The release notes walk them through it.

Because ad-hoc signatures change with every build, macOS treats each update as a new app for **Input Monitoring**. After updating, users may need to turn PokeNotch off and on again there. The release notes say so.

To drop both warnings later:

1. Join the Apple Developer Program and create a **Developer ID Application** certificate.
2. Store it (as a base64 `.p12`) and an app-specific password in repository secrets, import it into a temporary keychain in the workflow, and pass its name as `POKENOTCH_SIGN_IDENTITY`.
3. Sign with `--options runtime --timestamp` (hardened runtime), then run `xcrun notarytool submit --wait` and `xcrun stapler staple` on the `.dmg`.

## Auto-updates

Sparkle is in the app but stays off: `Info.plist` has no feed or key, so it can never offer the old NotchLand updates. To turn it on, generate a new EdDSA key pair, publish an `appcast.xml` (for example as a release asset), and add `SUFeedURL` and `SUPublicEDKey` to `Info.plist`.
