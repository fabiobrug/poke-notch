# PokeNotch — Fase 0: Auditoria do fork NotchLand

> Base: [scienceLabwork/NotchLand](https://github.com/scienceLabwork/NotchLand) @ `main` (21 commits).
> Auditado com Xcode 26.6 (build 17F113) em macOS 26 / Apple Silicon.
> Baseline verificado: **build OK** + **testes OK** (6 testes, 2 suites) antes de qualquer alteração.

## Decisões do projeto (confirmadas)

| Tema | Decisão |
|---|---|
| Alvo mínimo macOS (MVP) | **macOS 26** (mantém o alvo do fork; sem refatoração de compatibilidade agora). Baixar para 14 fica para fase de polish. |
| Bundle identifier | `com.basehit.PokeNotch` (testes: `com.basehit.PokeNotchTests`) |
| Development Team | vazio por enquanto (assinatura ad-hoc/local). Team ID entra no release notarizado. |
| UI | SwiftUI + AppKit nativo (sem Electron/RN/Tauri/WebView) |

## Stack e configuração do fork

- **Formato do projeto:** `objectVersion = 77` (exige Xcode 16+; criado no 26.4.1). Usa `PBXFileSystemSynchronizedRootGroup` — arquivos são incluídos por pasta, sem referências explícitas no `.pbxproj`. Adicionar arquivo = soltar na pasta.
- **Dependências SPM:** Sparkle `2.9.3` (updates OTA), Lottie `4.6.0` (onboarding).
- **Concorrência:** `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`, Swift 5 mode.
- **Sandbox:** OFF (`ENABLE_APP_SANDBOX = NO`) — necessário p/ CGEventTap e MediaRemote. Hardened Runtime ON.
- **Agente de menu bar:** `LSUIElement = YES` (Release) / `NSApp.setActivationPolicy(.accessory)`.
- **Testes:** swift-testing (`import Testing`, `@Test`), não XCTest.
- **Sem `.github/` (CI inexistente), sem `.entitlements`, sem `.xcscheme` compartilhado.**

## Arquitetura (fluxo)

`PokeNotchApp` (`@main`, cena `Settings`) → `AppDelegate` (composition root) instancia todos os controllers como `lazy var`, injeta em `WindowManager`, chama `.start()/.stop()`. `WindowManager` cria **um** `NSPanel` e injeta os controllers no ambiente SwiftUI de `FloatingNotchView`, que roteia estados por **`branchKey`**.

### Componentes-chave (PRESERVAR)

| Arquivo | Papel | Notas para PokeNotch |
|---|---|---|
| `WindowManager.swift` (1055 l.) | NSPanel único de "envelope constante"; posição relativa ao notch físico; Spaces/fullscreen; hover polling (Timer 50 ms + `NSEvent.mouseLocation`); swipe de trackpad; status item; SMAppService (launch at login). | `currentVisibleSize()` e `panelEnvelopeSize()` calculam o tamanho do notch por **estado de feature** → precisam ser reescritas ao trocar features do NotchLand pelas do Pokémon. |
| `AppState.swift` | Máquina de estados hover/expand (spring Dynamic Island). | Reutilizar como está. |
| `FloatingNotchView.swift` (1617 l.) | Superfície SwiftUI: `NotchShape` (silhueta com ombros côncavos), coreografia de transição, roteamento por `branchKey`. | **Ponto de inserção dos estados Pokémon** (companion idle, xp gain, level up, encounter, evolution). Maior esforço de "strip": as features descartáveis são *branches* aqui, não módulos separados. |
| `HoverTracker.swift` | Hover confiável via `NSTrackingArea` (o `.onHover` falha em panel non-activating). | Reutilizar. |
| `NotchSettings.swift` | Fonte única de settings; UserDefaults via `didSet`; `ObservableObject`. | Estender com flags do PokeNotch; podar flags de features removidas. |
| `SkyLightWindowBridge.swift` | Attach do painel ao Space certo / lockscreen via **SkyLight (private)**, isolado com `dlopen`/`dlsym` e no-op fallback. | Padrão de isolamento de private API a manter. |

### Mídia / HUD / Sparkle (PRESERVAR)

- **`NowPlayingService`** `@MainActor ObservableObject`, `@Published track: Track?`; comandos `togglePlayPause() / nextTrack() / previousTrack() / seek(to:)`. Delega tudo ao helper.
- **`MediaRemoteHelper`** — **private API MediaRemote**, acessada de forma indireta: escreve um script Swift em tmp e roda `/usr/bin/swift <script>` como subprocesso assinado pela Apple (contorna macOS 15.4+ que remove o dict de Now-Playing de processos não-Apple), lendo JSON por stdout; auto-restart. **Hack load-bearing — manter verbatim.**
- **`NowPlayingView`** (SwiftUI puro): `NowPlayingCollapsedView`, `NowPlayingExpandedView`, `MarqueeText`, `EQBarsView`, `enum NowPlayingMetrics`, extração de cor dominante do artwork.
- **`HUDController`** `@MainActor` — volume/brilho: **CoreAudio** (listener de volume/mute do output default), **DisplayServices (private, dlopen)** p/ brilho, **CGEvent tap** p/ interceptar teclas de mídia e suprimir o HUD nativo (exige Accessibility). Expõe `current: Kind?`. `VolumeService` do PokeNotch pode envolver isto.
- **`HUDBarView`** — view do HUD (ícone+barra). Trivial manter.
- **`UpdaterController`** — wrapper `SPUStandardUpdaterController` (Sparkle). Consumido só por `AboutSettingsView` + menu.

### Settings & Onboarding (KEEP/adaptar)

`SettingsView` (shell que troca por `SettingsSection`), `SettingsSidebar` (`enum SettingsSection`), `GeneralSettingsView` (⚠️ acopla `focusMode`), `BehaviorSettingsView` (usa `hud`), `AppearanceSettingsView` (limpo), `AboutSettingsView` (usa `updater`), `DebugSettingsView` (maior consumidor de controllers descartáveis — será esvaziado), `OnboardingView`/`OnboardingFeaturesStepView`/`OnboardingPermissionsStepView` (usa Lottie + EventKit; adaptar passos de permissão).

### Features DESCARTÁVEIS (remover/desacoplar)

Calendar (`CalendarService`/`CalendarNotchView`/`CalendarSettingsView` — EventKit), Battery (`BatteryAlertController`/`BatteryAlertView`/`BatteryStatus` — IOKit.ps), AirDrop (`AirDropController`/`AirDropZoneView`), FocusMode (`FocusModeController`/`FocusModeAlertView` — notif. `_NSDoNotDisturb*` privada), ScreenLock (`ScreenLockController`/`LockScreenAlertView` — `com.apple.screenIsLocked`), EventCountdown (`EventCountdownController`/`EventCountdownChipView`/`EventDetailHeroView` — depende de Calendar), LiveActivity + fontes (`LiveActivityController`, `AudioDeviceActivitySource`, `NotchTimerController`, `DownloadsActivitySource`).

> **Nota:** as fontes de Live Activities já são construídas mas **não iniciadas** (comentário no `AppDelegate`, "temporarily unwired").

**Remover uma feature toca 4 pontos:** `AppDelegate` (own+start+stop), `WindowManager` (env inject + geometria), `FloatingNotchView` (env prop + branch + layout math), `DebugSettingsView`. `EventCountdownChipMetrics` é referenciado pela matemática de layout de `FloatingNotchView` — cuidado ao remover.

## Problemas encontrados

1. `DEVELOPMENT_TEAM = H7RVWCMKF5` e bundle ids `com.rudrashah.*` (autor original) — trocar.
2. Nenhum scheme compartilhado no disco → CI precisa de `xcshareddata/xcschemes/PokeNotch.xcscheme`.
3. Warning pré-existente: "Copy Bundle Resources build phase contains this target's Info.plist file" — corrigir num passe de limpeza.
4. Feed Sparkle aponta p/ `scienceLabwork/NotchLand` + chave EdDSA do autor — gerar novo par de chaves e novo feed.
5. Deployment target 26.3 diverge do pedido macOS 14 (aceito manter no MVP por decisão).

## Plano de refatoração (ordem segura)

1. **Baseline verde** ✅ (build + testes no fork original).
2. **Rename incremental** NotchLand→PokeNotch (pastas, `.xcodeproj`, targets, module, bundle ids, scheme compartilhado, `@testable import`, strings de UI) → rebuild verde.
3. **CI** (`.github/workflows/ci.yml`: build + test sem assinatura).
4. **Strip desacoplado** das features não usadas (por feature, mantendo verde a cada remoção): Calendar+EventCountdown → Battery → AirDrop → Focus → ScreenLock → LiveActivity/fontes. Reescrever `currentVisibleSize`/`panelEnvelopeSize`/branches.
5. **Fundação Pokémon** (PokeAPIClient, SwiftData, SpriteCache, starter) — Fase 2+.

Fases seguintes conforme o roteiro do produto (ver `docs/ROADMAP.md`).
