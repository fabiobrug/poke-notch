# PokeNotch — Roadmap & progresso

Companion Pokémon nativo (SwiftUI + AppKit) que vive na área do notch, com XP por
produtividade (teclado + commits do GitHub), level up, evolução, encounters, Box,
Now Playing e volume. Fork de NotchLand. Persistência 100% local (SwiftData).

**Regra de ouro:** a cada fase → `build` + `test` verdes antes de avançar. Nunca commitar quebrado.

## Status das fases

- [x] **Fase 0 — Auditoria** (`docs/AUDIT.md`). Baseline do fork compila + testa.
- [ ] **Fase 1 — Fork limpo** — rename NotchLand→PokeNotch, CI, baseline verde. *(em andamento)*
- [ ] **Fase 2 — Fundação Pokémon** — `PokeAPIClient`, modelos SwiftData, `SpriteCache`, seleção de starter.
- [ ] **Fase 3 — Pokémon no notch** — companion ativo, collapsed/expanded UI, idle animations.
- [ ] **Fase 4 — Progressão** — `XPService`, `LevelService`, progress bar, level up.
- [ ] **Fase 5 — Keyboard tracking** — `PermissionManager`, CGEventTap listen-only, contador, XP.
- [ ] **Fase 6 — Evolução** — species/evolution-chain, `EvolutionRuleResolver`, UI.
- [ ] **Fase 7 — Encounters + Box** — `EncounterService`, pool, Box, seleção de ativo.
- [ ] **Fase 8 — GitHub** — token no Keychain, REST, dedupe por SHA, XP.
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
