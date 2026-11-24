# Contributing to PokeNotch

Thanks for your interest in PokeNotch! Bug reports, fixes, features, art ideas and docs
are all welcome.

## Getting set up

```bash
git clone git@github.com:kizzcross/poke-notch.git
cd poke-notch
open PokeNotch.xcodeproj
```

PokeNotch is a plain Xcode project (no `Package.swift`). Its dependencies, **Sparkle** and
**Lottie**, are resolved by Xcode through Swift Package Manager the first time you open it.

### Signing

The project has no Development Team set, so it builds unsigned out of the box. For daily
use, sign every build with the same identity, so macOS keeps the **Input Monitoring**
permission across rebuilds:

```bash
scripts/make-dev-cert.sh   # once: creates a self-signed "PokeNotch Dev" certificate
scripts/dev-run.sh         # build, re-sign and relaunch
```

App Sandbox is **off** and Hardened Runtime is **on**.

## Building and testing

```bash
# Build (Debug)
xcodebuild -project PokeNotch.xcodeproj -scheme PokeNotch -configuration Debug \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM="" build

# Run the tests (Swift Testing, hosted in the app target)
xcodebuild -project PokeNotch.xcodeproj -scheme PokeNotch \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM="" test
```

The tests never start the real app or touch your save, and they never call the real
PokéAPI (they use fixtures).

## Project conventions

- **Green before moving on.** Every change builds and passes the tests. Don't commit broken code.
- **Privacy is a rule, not a setting.** Keyboard tracking counts keystrokes and never
  records them. Tokens live only in the Keychain. Never log tokens or typed content.
- **Your save is sacred.** SwiftData models are versioned (`PokeNotchSchemaV1` and its
  migration plan). Small extras go in `extras.json` with tolerant decoding, so old saves
  always load.
- **Concurrency:** the project sets `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, so types
  default to `@MainActor`. Mark pure value types and rules `nonisolated`. Keep heavy work
  off the main actor.
- **Logic you can test.** Put game and widget rules in pure types (see `PoketchRules.swift`,
  `XPService`, `EvolutionRuleResolver`) and cover them with tests.
- **Match the surrounding code.** There is no linter: read the neighboring files and follow
  their naming, comments and structure. The UI uses the handheld-game style tokens in
  `PokeUI` (Silom font, framed windows, ▶ cursor).
- **Adding a notch overlay?** A `Controller` publishes a `Presentation` whose `branchKey`
  is handled in `FloatingNotchView`. A new branch needs four touch points: the check in
  `branchKey`, a size case in `currentVisibleSize(for:)`, a content case in
  `branchView(for:)`, and a matching size case in `WindowManager.currentVisibleSize()`
  for the hover hit-test.
- New `.swift` files dropped into `PokeNotch/` are picked up automatically (synchronized
  file groups), so no `project.pbxproj` edit is needed.

## Pull requests

- Open an **issue** first for anything bigger than a small fix.
- Keep PRs focused. Describe what changed and how you tested it (screenshots for UI).
- Make sure the project builds and the tests pass before asking for review.

## License

By contributing, you agree that your contributions are licensed under the
[Apache License 2.0](LICENSE), the same license as the project.
