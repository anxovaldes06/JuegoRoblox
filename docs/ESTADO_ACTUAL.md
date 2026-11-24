# ESTADO ACTUAL — MI JUEGO (pre-sincronización Argon)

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

El backup viejo permanece además en `mi-juego-roblox\backup\` e ignorado por Git.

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

## Herramienta destructiva (aislada)

`tools\ConstruirMapaMedieval_Completo.lua` hace `Workspace.MapaMedieval:Destroy()` y borra
`SpawnLocation`, `Baseplate` y `MM_*`. Está copiada bajo `tools\` (fuera de todo `$path`)
y **nunca debe ejecutarse en este place**.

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

## Verificación pendiente

1. Pegar el bloque de audit en la barra de comandos de Studio y guardar la salida aquí.
2. Exportar los 5 scripts a `_staging\studio_export\` y los 3 modelos a `exports\studio\`.
3. Volver a ejecutar `argon sourcemap` tras la Fase 2 y comparar.
