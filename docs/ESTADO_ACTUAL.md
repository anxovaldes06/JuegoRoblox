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

## Arbol fuente (19 archivos)

```
src/
  Client/
    AnimacionEnemigos.client.luau
    Main.client.luau
  Equipamiento/
    ControlArma.client.lua
    ControlEscudo.client.lua
  Gui/
    FeedbackDano/FeedbackDano.client.lua
    HUDMisionNivel/HUDMisionNivel.client.lua
    MenuJuego/MenuJuego.client.lua
    MenuNPCs/MenuNPCs.client.lua
    PanelAtributos/PanelAtributos.client.lua
  Server/
    EstadisticasJugador.server.lua
    IAEnemigos.server.luau
    Main.server.luau
    SistemaCombate.server.lua
    SistemaEconomia.server.lua
    SistemaMisiones.server.lua
  ServerStorage/
    HerramientasMapa/ConstruirMapaMedieval_Completo.lua
  Shared/
    AnimadorEnemigos.luau
    ConfigEnemigos.luau
    Hello.luau
```

Las carpetas vacias `src/Server/Espada`, `src/ServerStorage/Espada`, `src/ServerStorage/Shared`, `src/Equipamiento/Espada` y `src/Equipamiento/Escudo` se eliminaron. `src/Server/SistemaRebirth.server.lua` tambien se elimino: no estaba mapeado y su UI ya habia sido retirada. El escudo del servidor se integro en `SistemaCombate`, por lo que `SistemaEscudo.server.lua` dejo de existir.

## Mapeo en `default.project.json`

| Servicio | Instancias declaradas |
|---|---|
| `ReplicatedStorage` | `Hello`, `ConfigEnemigos`, `AnimadorEnemigos` (ModuleScripts), `Remotes` (Folder, `$keepUnknowns`) |
| `ServerScriptService` | `EstadisticasJugador`, `IAEnemigos`, `Main`, `SistemaCombate`, `SistemaEconomia`, `SistemaMisiones` |
| `ServerStorage` | `Espada` (Tool) > `ControlArma`, `HerramientasMapa` > `ConstruirMapaMedieval_Completo` |
| `StarterGui` | `FeedbackDano` (20, `IgnoreGuiInset`), `HUDMisionNivel` (5), `MenuJuego` (10), `MenuNPCs` (12), `PanelAtributos` (8) — DisplayOrder entre parentesis |
| `StarterPlayerScripts` | `Main`, `ControlEscudo`, `AnimacionEnemigos` |

`ReplicatedStorage.Remotes` se declara vacia con `$keepUnknowns`; los eventos se crean en runtime con `asegurarRemote` y los ya existentes en Studio se conservan. `Workspace.MapaMedieval` no se declara: queda protegido por omision.

## Sistemas

- **Combate y escudo**: `SistemaCombate` es la unica autoridad. Resuelve ataque con espada, bloqueo con escudo, drenaje/regeneracion de estamina y mitigacion por `Defensa` de `Perfil`. `ControlEscudo` solo envia `EscudoEstado` y muestra el HUD; no hay `_G` ni remotes duplicados.
- **IA y animacion de enemigos**: `IAEnemigos` detecta Arana, Golem, Lobo y Bandido en `MapaMedieval` y `EnemigosMision` (por nombre o atributo `TipoEnemigo`), cambia las `WeldConstraint` de sus extremidades por `Motor6D` (una sola vez, atributo `RigProcedural`), desancla las piezas y los mueve con `Humanoid:MoveTo` (aggro 35, desaggro 55, regreso al spawn). Los ataques se sincronizan con los atributos `EstadoIA` y `AtaqueSeq`; el dano se pide a `SistemaCombate` mediante `ServerStorage.EventosCombate.DanarJugadorPorEnemigo` (escudo + Defensa). Con `IAControlada = true` el contraataque periodico antiguo de `SistemaCombate` queda inactivo. `AnimacionEnemigos` anima los `Motor6D` en cliente con `AnimadorEnemigos` (sin AnimationIds). `FeedbackDano` (remote `FeedbackDano`) muestra destello rojo de 0.4 s, sonido, sacudida de camara y retroceso con `LinearVelocity`.
- **Menu de NPCs**: `SistemaEconomia` crea `AbrirMenuNPC` / `AccionMenuNPC` y conecta los prompts `HablarHerrero`, `HablarMercader` y `HablarCazador`. `MenuNPCs` es el ScreenGui cliente.
- **Constructor del mapa**: unica copia en `src/ServerStorage/HerramientasMapa/ConstruirMapaMedieval_Completo.lua`. Destruye `Workspace.MapaMedieval` y lo reconstruye: ejecutar solo de forma intencionada desde el Command Bar en modo Edit.
- **Rebirth**: retirado de la UI. No hay Script ni ScreenGui mapeados; los remotes antiguos permanecen en Studio pero sin uso.

## Verificacion de sincronizacion

Los 19 scripts mapeados se comparan byte-a-byte (hash Lua `h=(h*31+byte)%2147483647`) entre disco y Studio. El 2026-11-24, tras corregir el nombre de `AnimacionEnemigos.client.luau` (antes el `$path` apuntaba a `AnimacionEnemigos.luau`, que no existia), se reinicio `argon serve --host localhost --port 8000` y se sincronizaron los 19 scripts: todos coinciden. Los nuevos: `ConfigEnemigos` `3847|1908556813`, `AnimadorEnemigos` `12818|1968602411`, `IAEnemigos` `36041|1236383164`, `AnimacionEnemigos` `2760|1919782424`, `FeedbackDano` `10037|1642618793`; `SistemaCombate` paso a `23233|98522452`. Los archivos con CRLF se escriben en Studio reconstruyendo `\\r\\n` explicitamente, porque asignar el texto directamente normaliza los saltos a LF y cambia el hash.

Prueba de ejecucion en Studio (Play, servidor + cliente): 14 enemigos con tag `EnemigoIA`, 131 `Motor6D` creados, `ServerStorage.EventosCombate.DanarJugadorPorEnemigo` disponible, remoto `FeedbackDano` en `ReplicatedStorage.Remotes`, `FeedbackDano` en `PlayerGui` y `AnimacionEnemigos` corriendo en `PlayerScripts`. Unico mensaje en consola fue el aviso ya conocido de `DataStoreService` al ejecutar dentro de Studio. Se detuvo la prueba y Studio guardo la version 94 del place; Argon sigue sirviendo en `localhost:8000`.

Version 85 (registro previo): se eliminaron un ScreenGui `MenuNPCs` vacio duplicado y la carpeta obsoleta `Workspace.RecursosNodos` con 12 nodos viejos que ya no usa ningun sistema; los 6 `NodoSavia` dentro de los arboles del mapa si se conservan. `MenuNPCs.client.lua` y `ControlEscudo.client.lua` se guardaron con LF en disco porque Argon los crea con ese formato (`ignore_line_endings = true`).

## Backups

| Archivo | Fecha |
|---|---|
| `C:\Users\anxov\Documents\RobloxBackups\MI_JUEGO_preArgon_20261124.rbxl` | 2026-11-24 12:47:26 |
| `C:\Users\anxov\Documents\RobloxBackups\historial\MI_JUEGO_copia_OLD_20261124.rbxl` | 2026-11-24 10:09:39 |

No hay copias `.rbxl` dentro del repositorio.

## Historico

Las fases 1a/2 de la migracion Argon, los duplicados resueltos y el inventario original se conservan en el historial de Git de este archivo.
