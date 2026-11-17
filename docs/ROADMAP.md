# PokeNotch — Roadmap & progresso

Companion Pokémon nativo (SwiftUI + AppKit) que vive na área do notch, com XP por
produtividade (teclado + commits do GitHub), level up, evolução, encounters, Box,
Now Playing e volume. Fork de NotchLand. Persistência 100% local (SwiftData).

**Regra de ouro:** a cada fase → `build` + `test` verdes antes de avançar. Nunca commitar quebrado.

## Status das fases

- [x] **Fase 0 — Auditoria** (`docs/AUDIT.md`). Baseline do fork compila + testa.
- [x] **Fase 1 — Fork limpo** — rename NotchLand→PokeNotch, scheme compartilhado, CI, baseline verde. ✅
- [x] **Fase 2 — Fundação Pokémon** — `PokeAPIClient` (+cache TTL), modelos SwiftData, `SpriteCache`, `EvolutionGraph`, `StarterCatalog`, testes (16 verdes). Falta só a UI de starter (vai na Fase 3). ✅
- [x] **Fase 3 — Pokémon no notch** — `GameStore`+`ModelContainer` injetados no painel; branches novas em `FloatingNotchView`: `collapsed-bare`→companion, `expanded-bare`→card (sprite/Lv/XP/atividade), `expanded-starter`→picker após o wizard do NotchLand. Idle animations + Reduce Motion. Compila, sobe sem crash, 31 testes verdes. *(fluxo interativo onboarding→starter→companion a validar rodando o app)*
- [x] **Fase 4 — Progressão (lógica)** — `XPService`, `LevelService`, `KeyboardXPConverter`, `XPTransaction`, testes (15 verdes). Progress bar/level-up UI entram na Fase 3. ✅
- [x] **Fase 5 — Keyboard tracking** — `KeyEventClassifier` (conta caracteres, **nunca** conteúdo), `PermissionManager` (Input Monitoring/Accessibility), `KeyboardActivityTracker` (CGEventTap listen-only, flush em batch → `XPService`), seção **Productivity** nas Settings com nota de privacidade e fluxo de permissão contextual. Testes verdes. ✅ (Starters: agora TODAS as gerações + Pikachu + Eevee, grade rolável.)
- [x] **Fase 6 — Evolução** — `EvolutionRuleResolver` (trade/item/friendship→nível), `EvolutionService` (via `EvolutionGraph` cacheado), branch `expanded-evolution` com prompt "X can evolve!" + Evolve/Later + glow, auto-expand, swap de species + sprite + persistência. Nunca evolui sozinho. Testes verdes. ✅
- [x] **Fase 7 — Encounters + Box** — `EncounterMilestone` (dispara a cada N XP, dedupe por marco), `PokemonPool` (gerações + raridade legendary, só espécies base), `EncounterService` (shiny roll, `PendingEncounter` persistido, sobrevive restart), branch `expanded-encounter` ("A wild X appeared!" + Add to Box/Later), **Box** com grid (set companion, favorite, indicadores active/shiny), abas Companion/Box no notch expandido. Testes verdes. ✅
- [x] **Fase 8 — GitHub** — `KeychainService` (token só no Keychain), `GitHubClient` (PAT via Bearer), `GitHubCommitProcessor` (dedupe SHA, ignora merges/bots), `GitHubService` (sync + polling 10min + Sync Now), `ProcessedCommit` idempotente, seção **GitHub** nas Settings (PAT digitado no app → Keychain, avatar/username, commits hoje, XP, Disconnect). Testes verdes. ✅ *(testar live = você conecta seu PAT no app)*
- [ ] **Fase 9 — Mídia** — integrar companion com Now Playing + volume.
- [ ] **Fase 10 — Polish** — settings, offline, animações, acessibilidade.
- [ ] **Fase 11 — Release** — signing, notarização, Sparkle, GitHub Release.

## Convenções

- Privacidade obrigatória: keyboard tracking só conta caracteres (nunca conteúdo); tokens só no Keychain.
- Concorrência: `async/await` + actors; `@MainActor` na UI; nada pesado na MainActor.
- Private APIs isoladas atrás de service/protocol com fallback (padrão `SkyLightWindowBridge`).
- `os.Logger` por categoria: app, pokemon, pokeapi, github, keyboard, xp, media, cache. Nunca logar tokens/conteúdo digitado.
- Sem PokeAPI real em testes (usar mocks/fixtures).

## Comandos

```bash
# Build (sem assinatura)
xcodebuild -project PokeNotch.xcodeproj -scheme PokeNotch -configuration Debug \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM="" build

# Testes
xcodebuild -project PokeNotch.xcodeproj -scheme PokeNotch \
  -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO DEVELOPMENT_TEAM="" test
```
