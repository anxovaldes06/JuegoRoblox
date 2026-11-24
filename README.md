# MI JUEGO (Roblox / Argon)

Place: `MI JUEGO` (placeId `129075104324994`, universeId `10778725794`).

`src/` es la fuente de verdad. `default.project.json` decide que se sincroniza con Roblox Studio mediante Argon. `sourcemap.json` es generado y esta ignorado por Git.

## Estructura

```
src/
  Client/       Main (StarterPlayerScripts)
  Equipamiento/ ControlArma + ControlEscudo (inputs de cliente)
  Gui/          ScreenGuis de StarterGui
  Server/       SistemaCombate (espada + escudo + dano), economia, misiones...
  ServerStorage/HerramientasMapa/   Constructor del mapa
  Shared/       ModuleScripts de ReplicatedStorage
```

## Comandos

```bash
argon sourcemap   # regenerar sourcemap.json tras cambiar default.project.json
argon serve       # servidor local para el plugin de Argon en Studio
argon build       # construir el place
```

Con el plugin de Argon conectado a `localhost:8000`, acepta el diff para aplicar los cambios en Studio. `Keep Unknowns = true` protege todo lo no declarado (mapa, remotes, etc.).

## Documentacion

- `docs/ESTADO_ACTUAL.md` — estado actual, inventario y verificacion de sincronizacion.
- `docs/GEMINI_HANDOFF_HUD_Y_SISTEMAS.md` — handoff historico (no copiar su JSON ni su codigo).
- `docs/README_Rebirth.md` — documento historico del sistema Rebirth retirado de la UI.
