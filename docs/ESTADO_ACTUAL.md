# ESTADO ACTUAL — MI JUEGO

- Place: `MI JUEGO` (placeId `129075104324994`, universeId `10778725794`)
- Argon: `2.0.29` (`argon serve --host localhost --port 8000`)
- Fuente de verdad: `src/` + `default.project.json`. `sourcemap.json` es generado.
- Ultima actualizacion: 2026-11-25

## Configuracion del plugin Argon

- `Keep Unknowns = true`
- `Initial Sync Priority = Server`
- `Two-Way Sync = false`
- Sync/auto-apply on save: desactivado (los cambios se aplican aceptando el diff en Studio)

## Arbol fuente (23 archivos; `AnimacionCombate` y `AnimacionJugadores` son nuevos)

```
src/
  Client/
    AnimacionEnemigos.client.luau
    AnimacionJugadores.client.luau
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
    AnimacionCombate.luau
    AnimacionJugador.luau
    AnimadorEnemigos.luau
    ConfigEnemigos.luau
    Hello.luau
    ModelosEquipo.luau
```

Las carpetas vacias `src/Server/Espada`, `src/ServerStorage/Espada`, `src/ServerStorage/Shared`, `src/Equipamiento/Espada` y `src/Equipamiento/Escudo` se eliminaron. `src/Server/SistemaRebirth.server.lua` tambien se elimino: no estaba mapeado y su UI ya habia sido retirada. El escudo del servidor se integro en `SistemaCombate`, por lo que `SistemaEscudo.server.lua` dejo de existir.

## Mapeo en `default.project.json`

| Servicio | Instancias declaradas |
|---|---|
| `ReplicatedStorage` | `Hello`, `ConfigEnemigos`, `AnimadorEnemigos`, `ModelosEquipo`, `AnimacionJugador`, `AnimacionCombate` (ModuleScripts), `Remotes` (Folder, `$keepUnknowns`, declara `UsarPocion`) |
| `ServerScriptService` | `EstadisticasJugador`, `IAEnemigos`, `Main`, `SistemaCombate`, `SistemaEconomia`, `SistemaMisiones` |
| `ServerStorage` | `Espada` (Tool) > `ControlArma`, `HerramientasMapa` > `ConstruirMapaMedieval_Completo` |
| `StarterGui` | `FeedbackDano` (20, `IgnoreGuiInset`), `HUDMisionNivel` (5), `MenuJuego` (10), `MenuNPCs` (12), `PanelAtributos` (8, `ZIndexBehavior = Sibling`) — DisplayOrder entre parentesis |
| `StarterPlayerScripts` | `Main`, `ControlEscudo`, `AnimacionEnemigos`, `AnimacionJugadores` |

`ReplicatedStorage.Remotes` se declara vacia con `$keepUnknowns`; los eventos se crean en runtime con `asegurarRemote` y los ya existentes en Studio se conservan. `Workspace.MapaMedieval` no se declara: queda protegido por omision.

## Sistemas

- **Combate y escudo**: `SistemaCombate` es la unica autoridad. Resuelve ataque con espada, bloqueo con escudo, estamina y mitigacion por `Defensa` de `Perfil`. `ControlEscudo` solo envia `EscudoEstado` y muestra el HUD; no hay `_G` ni remotes duplicados.
- **Escudo (Fase 1, 2026-11-25)**: se alza con **F** (o L2 del mando / boton tactil; el Click Derecho solo con el raton bloqueado en Shift-Lock o primera persona, para no chocar con el giro de camara). Alzarlo cuesta 12 de estamina **una vez** (-1 por nivel de escudo, minimo 6); sostenerlo no gasta nada y la estamina no se regenera mientras esta alzado. Bloquea el **100%** de **un** golpe y se baja solo; enfriamiento de 2.0 s tras bloquear y 1.0 s tras soltarlo o agotar la guardia (2.5 s maximo), -6% por nivel de escudo (minimo 60%). Con el escudo alzado no se ataca. `EscudoFeedback` envia `listoEn`, `cooldownTotal`, `guardiaHasta` (tiempo `GetServerTimeNow`) para la barra del HUD. Causa del bug antiguo: el escudo iba en Click Derecho (el boton con el que Roblox gira la camara) y el servidor drenaba 16 estamina/s mientras estaba alzado.
- **Animaciones de jugador replicadas**: el place usa el nuevo sistema de articulaciones de avatar (las juntas R15 son `AnimationConstraint`, no `Motor6D`), por eso las animaciones procedurales anteriores no se veian. `AnimacionJugador` soporta ambos tipos (en `AnimationConstraint` modifica `Attachment0.CFrame`, equivalente a `C0`). `AnimacionCombate` (Shared, solo cliente) contiene las poses: 3 tajos de espada alternos (diagonal, reves horizontal, vertical descendente) con sonido `swordslash`, guardia del escudo con muelle y retroceso + chispas + sonido metalico (`rbxassetid://9119072660`) al bloquear. El jugador local se anima al instante desde `ControlArma`/`ControlEscudo`; `SistemaCombate` publica en atributos del Player `AnimTajo` (Vector2 seq, variante, tras validar el remote `AnimacionCombate`), `Bloqueando` y `AnimBloqueo`, y `AnimacionJugadores` reproduce las animaciones de los demas jugadores (hasta 220 studs).
- **Panel de Atributos**: el ScreenGui tenia `ZIndexBehavior.Global` y los textos de cada fila (ZIndex 1) quedaban debajo de la tarjeta (ZIndex 26), por eso no se veia el nombre del atributo. Ahora es `Sibling` y cada texto lleva ZIndex = padre + 1.
- **IA y animacion de enemigos**: `IAEnemigos` detecta Arana, Golem, Lobo y Bandido en `MapaMedieval` y `EnemigosMision` (por nombre o atributo `TipoEnemigo`), cambia las `WeldConstraint` de sus extremidades por `Motor6D` (una sola vez, atributo `RigProcedural`), desancla las piezas y los mueve con `Humanoid:MoveTo` (aggro 35, desaggro 55, regreso al spawn). Los ataques se sincronizan con los atributos `EstadoIA` y `AtaqueSeq`; el dano se pide a `SistemaCombate` mediante `ServerStorage.EventosCombate.DanarJugadorPorEnemigo` (escudo + Defensa). Con `IAControlada = true` el contraataque periodico antiguo de `SistemaCombate` queda inactivo. `AnimacionEnemigos` anima los `Motor6D` en cliente con `AnimadorEnemigos` (sin AnimationIds). `FeedbackDano` (remote `FeedbackDano`) muestra destello rojo de 0.4 s, sonido, sacudida de camara y retroceso con `LinearVelocity`.
- **Menu de NPCs**: `SistemaEconomia` crea `AbrirMenuNPC` / `AccionMenuNPC` y conecta los prompts `HablarHerrero`, `HablarMercader` y `HablarCazador`. `MenuNPCs` es el ScreenGui cliente.
- **Equipo (Espada y Escudo)**: `ModelosEquipo` genera por codigo la espada (`aplicarEspada(tool, nivel)`; el `Handle` es invisible y se conserva, nivel = `Perfil.Afilado`, acabado en 4 tramos 1 / 2-3 / 4-6 / 7+) y el escudo heraldico (`construirEscudo(nivel)`, nivel = `Perfil.NivelEscudo`). `SistemaCombate` entrega la espada al reaparecer, la reconstruye cuando cambia `Afilado`, y suelda el escudo a la mano izquierda con un `Motor6D` `AgarreEscudo` (`EscudoEquipado`; al bloquear solo se enciende su `Highlight` `Resplandor`). Las animaciones de espada y escudo estan descritas en "Animaciones de jugador replicadas" (el golpe se envia al servidor en el instante del tajo, sincronizado con el cooldown de 0.45 s).
- **Bandido**: la cara del modelo antiguo estaba en +Z del `HumanoidRootPart` y no tenia `GiroFrontal`, asi que la IA apuntaba la espalda al jugador. `IAEnemigos` detecta ahora el frente por las piezas de cara (ojos, nariz, hocico, bandana...) y fija `GiroFrontal` (0 o 180); el brazo del arma es el mas cercano al cuchillo y recibe `ConArma` en su `Motor6D`. `AnimadorEnemigos`: guardia con la hoja al frente, tajo por encima del hombro y estocada horizontal, torso con giro maximo de unos 14 grados.
- **Pociones**: `Perfil.Pociones` (DataStore, tope 20). Compra unica (`comprarPocion`, 35 Oro) usada por el catalogo de la Tienda (`MenuJuego`, id `Pocion`; `PocionVida` queda como alias) y por el menu del Mercader (`MenuNPCs`). `UsarPocion` (RemoteEvent) cura 50% de la vida maxima (minimo 60 HP) con validacion en servidor: vivo, con pociones, vida no llena y cooldown de 2 s. HUD: boton bajo ATRIBUTOS y tecla Q, con velo de enfriamiento, destello, sonido y particulas.
- **Constructor del mapa (v11)**: unica copia en `src/ServerStorage/HerramientasMapa/ConstruirMapaMedieval_Completo.lua`. Destruye `Workspace.MapaMedieval` y lo reconstruye; ademas **mueve** (no destruye) a `ServerStorage.MapaAnterior_Backup` los `NPC_Herrero` (habia 3), `NPC_Mercader`, `NPC_Cazador`, `PuestoMercader`, `CampamentoCazador`, `ZonaDeCaza` y `EnemigosMision` antiguos, y recrea Herreria, Tienda del Mercader, Zona del Cazador, Zona de Bandidos (4 `Bandido` en `Workspace.EnemigosMision`), calaveras y los tres NPC. Ejecutar solo de forma intencionada desde el Command Bar en modo Edit:
  `loadstring(game.ServerStorage.HerramientasMapa.ConstruirMapaMedieval_Completo.Source)()`
- **Rebirth**: retirado de la UI. No hay Script ni ScreenGui mapeados; los remotes antiguos permanecen en Studio pero sin uso.

## Verificacion de sincronizacion

Los 19 scripts mapeados se comparan byte-a-byte (hash Lua `h=(h*31+byte)%2147483647`) entre disco y Studio. El 2026-11-24, tras corregir el nombre de `AnimacionEnemigos.client.luau` (antes el `$path` apuntaba a `AnimacionEnemigos.luau`, que no existia), se reinicio `argon serve --host localhost --port 8000` y se sincronizaron los 19 scripts: todos coinciden. Los nuevos: `ConfigEnemigos` `3847|1908556813`, `AnimadorEnemigos` `12818|1968602411`, `IAEnemigos` `36041|1236383164`, `AnimacionEnemigos` `2760|1919782424`, `FeedbackDano` `10037|1642618793`; `SistemaCombate` paso a `23233|98522452`. Los archivos con CRLF se escriben en Studio reconstruyendo `\\r\\n` explicitamente, porque asignar el texto directamente normaliza los saltos a LF y cambia el hash.

Prueba de ejecucion en Studio (Play, servidor + cliente): 14 enemigos con tag `EnemigoIA`, 131 `Motor6D` creados, `ServerStorage.EventosCombate.DanarJugadorPorEnemigo` disponible, remoto `FeedbackDano` en `ReplicatedStorage.Remotes`, `FeedbackDano` en `PlayerGui` y `AnimacionEnemigos` corriendo en `PlayerScripts`. Unico mensaje en consola fue el aviso ya conocido de `DataStoreService` al ejecutar dentro de Studio. Se detuvo la prueba y Studio guardo la version 94 del place; Argon sigue sirviendo en `localhost:8000`.

Version 85 (registro previo): se eliminaron un ScreenGui `MenuNPCs` vacio duplicado y la carpeta obsoleta `Workspace.RecursosNodos` con 12 nodos viejos que ya no usa ningun sistema; los 6 `NodoSavia` dentro de los arboles del mapa si se conservan. `MenuNPCs.client.lua` y `ControlEscudo.client.lua` se guardaron con LF en disco porque Argon los crea con ese formato (`ignore_line_endings = true`).

Sincronizacion del 2026-11-25: los scripts modificados (ModelosEquipo `18482|759331334`, AnimacionJugador `4445|255965695`, AnimadorEnemigos `13889|596615181`, ControlArma `5798|1469949204`, ControlEscudo `9088|702711503`, SistemaCombate `24678|661926712`, SistemaEconomia `28426|581237687`, EstadisticasJugador `11390|1147317546`, IAEnemigos `37878|2106232310`, HUDMisionNivel `23198|38535174`, ConstruirMapaMedieval_Completo `153632|2147219952`) coinciden byte a byte con Studio. Se elimino de `ServerScriptService` un segundo `IAEnemigos` obsoleto (34866 bytes) que corria en paralelo con el vigente. Prueba en Play: rig de los 4 Bandidos con `GiroFrontal=0` y `ConArma` en el brazo derecho, el Bandido mira al jugador (producto escalar 1.00) y ataca de frente; `UsarPocion` cura +60 HP, descuenta 1 y rechaza el segundo uso por cooldown. `ConfigEnemigos`, `AnimacionEnemigos` y `FeedbackDano` solo difieren de Studio en CRLF/LF (no se tocaron).

Sincronizacion Fase 1 (2026-11-25): Argon no estaba en ejecucion, asi que los scripts se escribieron en Studio directamente (servidor HTTP local temporal + `execute_luau`) y se verificaron con el mismo hash: `AnimacionCombate` `13646|1913102521` (nuevo), `AnimacionJugador` `5404|221536275`, `AnimacionJugadores` `3494|1796894414` (nuevo), `ControlArma` `3099|1018315356`, `ControlEscudo` `9376|1737917589`, `HUDMisionNivel` `22464|2126868703`, `PanelAtributos` `8836|910258276`, `IAEnemigos` `37841|976070388` (CRLF), `SistemaCombate` `28010|1363471146`, `SistemaEconomia` `29030|1953410429`. Prueba en Play: F alza el escudo (estamina 110 -> 98 y se mantiene), se baja solo a los 2.5 s; golpe de Bandido con escudo = 0 de dano y escudo bajado, segundo golpe = 14 de dano; re-alzar durante el enfriamiento se rechaza ("RECARGANDO 0.6s"); arrastrar con Click Derecho no alza el escudo ni gasta estamina; el tajo rota el hombro derecho (1.11 rad) y publica `AnimTajo`; el panel de atributos muestra los nombres y +1 Fuerza sube 10 -> 13. Studio guardo la version 114.

## Backups

| Archivo | Fecha |
|---|---|
| `C:\Users\anxov\Documents\RobloxBackups\MI_JUEGO_preArgon_20261124.rbxl` | 2026-11-24 12:47:26 |
| `C:\Users\anxov\Documents\RobloxBackups\historial\MI_JUEGO_copia_OLD_20261124.rbxl` | 2026-11-24 10:09:39 |

No hay copias `.rbxl` dentro del repositorio.

## Historico

Las fases 1a/2 de la migracion Argon, los duplicados resueltos y el inventario original se conservan en el historial de Git de este archivo.
