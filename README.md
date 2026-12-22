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

El arbol de arriba es un resumen; el inventario completo de los 134 archivos esta en `docs/ESTADO_ACTUAL.md`.

## Comandos

```bash
argon sourcemap   # regenerar sourcemap.json tras cambiar default.project.json
argon serve       # servidor local para el plugin de Argon en Studio
argon build       # construir el place
```

Con el plugin de Argon conectado a `localhost:8000`, acepta el diff para aplicar los cambios en Studio. `Keep Unknowns = true` protege todo lo no declarado (mapa, remotes, etc.).

### Repomix

`repomix-output.xml` es el paquete completo del repo; se regenera con `npx repomix` despues de cambiar codigo para que incluya siempre los archivos actuales.

## Documentacion

- `docs/ESTADO_ACTUAL.md` — estado actual, inventario y verificacion de sincronizacion.
