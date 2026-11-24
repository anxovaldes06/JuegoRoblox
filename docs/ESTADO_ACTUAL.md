# ESTADO ACTUAL — MI JUEGO

- Place: `MI JUEGO` (placeId `129075104324994`, universeId `10778725794`)
- Argon: `2.0.29` (`argon serve --host localhost --port 8000`)
- Fuente de verdad: `src/` + `default.project.json`. `sourcemap.json` es generado.
- Ultima actualizacion: 2026-11-24

## Configuracion del plugin Argon

- `Keep Unknowns = true`
- `Initial Sync Priority = Server`
- `Two-Way Sync = false`
- Sync/auto-apply on save: desactivado (los cambios se aplican aceptando el diff en Studio)

## Arbol fuente (13 archivos)

```
src/
  Client/
    Main.client.luau
  Equipamiento/
    ControlArma.client.lua
    ControlEscudo.client.lua
  Gui/
    HUDMisionNivel/HUDMisionNivel.client.lua
    MenuJuego/MenuJuego.client.lua
    MenuNPCs/MenuNPCs.client.lua
    PanelAtributos/PanelAtributos.client.lua
  Server/
    EstadisticasJugador.server.lua
    Main.server.luau
    SistemaCombate.server.lua
    SistemaEconomia.server.lua
    SistemaMisiones.server.lua
  ServerStorage/
    HerramientasMapa/ConstruirMapaMedieval_Completo.lua
  Shared/
    Hello.luau
```

Las carpetas vacias `src/Server/Espada`, `src/ServerStorage/Espada`, `src/ServerStorage/Shared`, `src/Equipamiento/Espada` y `src/Equipamiento/Escudo` se eliminaron. `src/Server/SistemaRebirth.server.lua` tambien se elimino: no estaba mapeado y su UI ya habia sido retirada. El escudo del servidor se integro en `SistemaCombate`, por lo que `SistemaEscudo.server.lua` dejo de existir.

## Mapeo en `default.project.json`

| Servicio | Instancias declaradas |
|---|---|
| `ReplicatedStorage` | `Hello` (ModuleScript), `Remotes` (Folder, `$keepUnknowns`) |
| `ServerScriptService` | `EstadisticasJugador`, `Main`, `SistemaCombate`, `SistemaEconomia`, `SistemaMisiones` |
| `ServerStorage` | `Espada` (Tool) > `ControlArma`, `HerramientasMapa` > `ConstruirMapaMedieval_Completo` |
| `StarterGui` | `HUDMisionNivel` (5), `MenuJuego` (10), `MenuNPCs` (12), `PanelAtributos` (8) — DisplayOrder entre parentesis |
| `StarterPlayerScripts` | `Main`, `ControlEscudo` |

`ReplicatedStorage.Remotes` se declara vacia con `$keepUnknowns`; los eventos se crean en runtime con `asegurarRemote` y los ya existentes en Studio se conservan. `Workspace.MapaMedieval` no se declara: queda protegido por omision.

## Sistemas

- **Combate y escudo**: `SistemaCombate` es la unica autoridad. Resuelve ataque con espada, bloqueo con escudo, drenaje/regeneracion de estamina y mitigacion por `Defensa` de `Perfil`. `ControlEscudo` solo envia `EscudoEstado` y muestra el HUD; no hay `_G` ni remotes duplicados.
- **Menu de NPCs**: `SistemaEconomia` crea `AbrirMenuNPC` / `AccionMenuNPC` y conecta los prompts `HablarHerrero`, `HablarMercader` y `HablarCazador`. `MenuNPCs` es el ScreenGui cliente.
- **Constructor del mapa**: unica copia en `src/ServerStorage/HerramientasMapa/ConstruirMapaMedieval_Completo.lua`. Destruye `Workspace.MapaMedieval` y lo reconstruye: ejecutar solo de forma intencionada desde el Command Bar en modo Edit.
- **Rebirth**: retirado de la UI. No hay Script ni ScreenGui mapeados; los remotes antiguos permanecen en Studio pero sin uso.

## Verificacion de sincronizacion

Los 14 scripts mapeados se comparan byte-a-byte (hash Lua `h=(h*31+byte)%2147483647`) entre disco y Studio. El 2026-11-24 los 14 coincidieron tras aplicar el diff de Argon; `MenuNPCs.client.lua` y `ControlEscudo.client.lua` se guardaron con LF en disco porque Argon los crea con ese formato (`ignore_line_endings = true`). Studio guardo la version 85 del place (se eliminaron un ScreenGui `MenuNPCs` vacio duplicado y la carpeta obsoleta `Workspace.RecursosNodos` con 12 nodos viejos que ya no usa ningun sistema; los 6 `NodoSavia` dentro de los arboles del mapa si se conservan) y el plugin Argon quedo conectado a `localhost:8000` con estado `Synced`. Ejemplos: `SistemaCombate` `21129|2056851001`, `SistemaEconomia` `24788|961185362`, `ConstruirMapaMedieval_Completo` `64054|2128680947`.

## Backups

| Archivo | Fecha |
|---|---|
| `C:\Users\anxov\Documents\RobloxBackups\MI_JUEGO_preArgon_20261124.rbxl` | 2026-11-24 12:47:26 |
| `C:\Users\anxov\Documents\RobloxBackups\historial\MI_JUEGO_copia_OLD_20261124.rbxl` | 2026-11-24 10:09:39 |

No hay copias `.rbxl` dentro del repositorio.

## Historico

Las fases 1a/2 de la migracion Argon, los duplicados resueltos y el inventario original se conservan en el historial de Git de este archivo.
