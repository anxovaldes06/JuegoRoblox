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

El arbol de arriba es un resumen; el inventario completo de los 52 archivos esta en `docs/ESTADO_ACTUAL.md`.

## Comandos

```bash
argon sourcemap   # regenerar sourcemap.json tras cambiar default.project.json
argon serve       # servidor local para el plugin de Argon en Studio
argon build       # construir el place
```

Con el plugin de Argon conectado a `localhost:8000`, acepta el diff para aplicar los cambios en Studio. `Keep Unknowns = true` protege todo lo no declarado (mapa, remotes, etc.).

### Repomix

`repomix-output.xml` es el paquete completo (se regenera con `npx repomix`). Para pasarle a la IA solo los archivos que interesan en un momento dado:

```powershell
.\repomix-focus.ps1 TiendaChozas Voltereta
```

Genera `repomix-focus.xml` con **unicamente** esos archivos. Acepta rutas relativas (`src/Client/TiendaChozas.client.luau`), fragmentos del nombre (`TiendaChozas`) o globs (`**/AnimacionesExtra.luau`). Se puede cambiar el destino con `-Output repomix-chozas.xml`. Los archivos `repomix-focus*.xml` son ignorados por Git.

Equivalente manual:

```bash
npx repomix --config repomix.focus.config.json --include "src/Client/TiendaChozas.client.luau,src/Client/Voltereta.client.luau" --output repomix-focus.xml
```

`repomix.focus.config.json` tiene `include` vacio a proposito: asi `--include` manda y no se mezcla con los patrones del config completo.

## Documentacion

- `docs/ESTADO_ACTUAL.md` — estado actual, inventario y verificacion de sincronizacion.
