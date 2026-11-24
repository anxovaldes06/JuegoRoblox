# ESTADO ACTUAL — MI JUEGO (sincronización Argon completada)

- Place: `MI JUEGO`
- placeId: `129075104324994`
- universeId: `10778725794`
- Argon: `2.0.29`
- Commit baseline: `349b2f7` (`chore: baseline pre-Argon`)
- Fecha de registro: 2026-11-24

## Backups

| Archivo | Tamaño | Fecha | SHA-256 |
|---|---:|---|---|
| `C:\Users\anxov\Documents\RobloxBackups\MI_JUEGO_preArgon_20261124.rbxl` | 862.527 | 2026-11-24 12:47:26 | `D8B9193D30E5D5CB640379B6D2DBCB3CA9EFBF903BD3C30DB67ADB5EE4160358` |
| `C:\Users\anxov\Documents\RobloxBackups\historial\MI_JUEGO_copia_OLD_20261124.rbxl` | 855.960 | 2026-11-24 10:09:39 | `1AD3D45C98BAA6946304DB5F7801AB43D7EBC4068B72D944BCD18CED37BAFCEF` |

El backup viejo permanece además en `C:\Users\anxov\Documents\RobloxBackups\historial\`; no hay copias dentro del repositorio.

## Ajustes del plugin Argon (confirmados por el usuario)

- `Keep Unknowns = true`
- `Initial Sync Priority = Server`
- `Two-Way Sync = false`
- Sync/Auto-apply on save: desactivado

## Inventario conocido de Studio (PENDIENTE DE AUDIT)

Fuentes: `README_Rebirth.md`, código de `SistemaRebirth.server.lua` y `PanelRebirth.client.lua`.

### Protegido, NO declarado en `default.project.json`

- `Workspace.MapaMedieval` (+ `SpawnLocation`, `Baseplate`, `MM_*`) — Workspace no aparece en el árbol.
- `ReplicatedStorage.Remotes` — 17 RemoteEvents. Confirmados por código/README: `SolicitarRebirth`, `PedirEstadoRebirth`, `EstadoRebirth`, `RebirthCompletado`, `Aviso`. Faltan 12 nombres por inventariar.
- `StarterGui.HUDMisionNivel` y `StarterGui.MenuJuego` — exportar subtree completo antes de modelar.
- `ServerStorage.Espada` y `ServerStorage.Espada.ControlArma` — verificar `ClassName` real antes de modelar.

### Declarado en Fase 1a (solo archivos que existen en disco)

| Instancia | Clase | Archivo |
|---|---|---|
| `ReplicatedStorage.Hello` | ModuleScript | `src/Shared/Hello.luau` |
| `ServerScriptService.Main` | Script | `src/Server/Main.server.luau` |
| `ServerScriptService.SistemaRebirth` | Script | `src/Server/SistemaRebirth.server.lua` |
| `StarterPlayer.StarterPlayerScripts.Main` | LocalScript | `src/Client/Main.client.luau` |
| `StarterGui.PanelRebirth` | ScreenGui (`ResetOnSpawn=false`, `DisplayOrder=10`) | — |
| `StarterGui.PanelRebirth.PanelRebirth` | LocalScript | `src/Gui/PanelRebirth/PanelRebirth.client.lua` |

### Fase 2 (tras el audit y las exportaciones)

Añadir al JSON, solo con archivos no vacíos verificados:

- `ServerScriptService.EstadisticasJugador`, `SistemaMisiones`, `SistemaCombate`, `SistemaEconomia`
- `ServerStorage.Espada.ControlArma` (si `Espada` resulta ser `Folder`)
- `StarterGui.HUDMisionNivel` / `MenuJuego` con sus propiedades reales y LocalScript hijo
- Opcional: declarar los 17 RemoteEvents, solo con los nombres exactos del audit

## Constructor del mapa (fuente unica)

`src/ServerStorage/HerramientasMapa/ConstruirMapaMedieval_Completo.lua` es la unica copia y
la que Argon mapea a `ServerStorage.HerramientasMapa.ConstruirMapaMedieval_Completo`.
Al ejecutarse hace `Workspace.MapaMedieval:Destroy()` y reconstruye el mapa, por lo que
solo debe lanzarse de forma intencionada desde el Command Bar en modo Edit.

## Verificación Fase 1a (realizada)

`argon-rbx 2.0.29` ejecutado desde `C:\Proyectos` con `argon sourcemap`. Resultado:

- `ReplicatedStorage > Hello` (ModuleScript)
- `ServerScriptService > Main, SistemaRebirth` (Script)
- `StarterGui > PanelRebirth` (ScreenGui) `> PanelRebirth` (LocalScript)
- `StarterPlayer > StarterPlayerScripts > Main` (LocalScript)
- Ausentes: `Workspace`, `Remotes`, `Espada`, `HUDMisionNivel`, `MenuJuego`, `$children`
- Archivos vacíos: ninguno
- Los nombres repetidos `Main` y `PanelRebirth` están bajo padres distintos (no son duplicados)

Corrección aplicada: en Argon 2.0.29 la clave `$children` **no existe**; si se usa, Argon crea una
carpeta literal llamada `$children`. Los hijos se declaran como claves normales dentro del nodo.
`ServerStorage` queda declarado con `$keepUnknowns: true`; al no tener hijos, `argon sourcemap` no lo
emite, con lo que queda simplemente fuera de la gestión de Argon (protegido por omisión).

## Fase 2 aplicada (2026-11-24)

`default.project.json` ahora mapea, con `$keepUnknowns: true` en los servicios y **sin `Workspace`**:

- `ReplicatedStorage.Hello` y `ReplicatedStorage.Remotes` (`Folder`, 17 eventos conservados).
- `ServerScriptService`: `Main`, `SistemaRebirth`, `EstadisticasJugador`, `SistemaMisiones`,
  `SistemaCombate`, `SistemaEconomia`.
- `StarterPlayer.StarterPlayerScripts.Main`.
- `StarterGui`: `PanelRebirth`, `HUDMisionNivel`, `MenuJuego` (`ResetOnSpawn=false`, `DisplayOrder` 10/5/5).
- `ServerStorage.Espada` (`Tool`, `$keepUnknowns`, 5 Parts + `ControlArma`).

`sourcemap.json` regenerado con `argon sourcemap` (redirigido a archivo; el comando solo imprime
por stdout). No existen copias sueltas del constructor fuera de `src/`.

### Conexión del plugin

- `argon serve --host localhost --port 8000` activo (escucha en IPv4 e IPv6).
- Plugin Argon v2.0.23 conectado a `localhost:8000`, proyecto `MI JUEGO`, estado `Synced`.
- El error `Failed to connect!` desapareció tras dejar el servidor escuchando en el puerto 8000
  (el plugin reconecta automáticamente; no hizo falta pulsar `Connect` manualmente).

### Duplicados resueltos

- Se eliminaron los duplicados exactos previos: `SistemaRebirth` y `PanelRebirth`.
- Al aceptar el diff Fase 2, Argon recreó 8 nodos porque tenía un snapshot anterior; se conservó
  la copia correcta de cada par (la que coincide byte-a-byte con disco, o la que conserva los
  17 RemoteEvents / las 5 Parts de `Espada`) y se eliminó la otra.
- Inventario final: `ServerScriptService` 6, `StarterGui` 3, `Remotes` 17, `Espada` 6 hijos,
  `MapaMedieval` 18.953 descendientes, `StarterPlayerScripts` 1. **Sin duplicados.**

### Verificación VS Code ↔ Studio

Los 12 scripts mapeados tienen el mismo hash byte-a-byte en Studio y en disco (hash Lua
`h=(h*31+byte)%2147483647`). Se normalizaron `Main.server.luau`, `Main.client.luau` y
`Hello.luau` de CRLF a LF para que coincidieran exactamente. Ningún archivo mapeado contiene CR.

Copia de seguridad temporal previa al accept: `C:\Users\anxov\AppData\Local\Temp\opencode\presync_20261124\`.

### Pendiente

- Backup `.rbxl` fresco fuera de `C:\Proyectos` (requiere *Save to File* desde Studio).
- Commit de Git de la Fase 2.
