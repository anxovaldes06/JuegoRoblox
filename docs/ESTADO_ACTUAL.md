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

## Arbol fuente (28 archivos)

```
src/
  Client/
    AmbienteRio.client.luau
    AnimacionEnemigos.client.luau
    AnimacionJugadores.client.luau
    Main.client.luau
    ReaccionesCombate.client.luau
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
    TablonClasificacion.server.luau
  ServerStorage/
    HerramientasMapa/
      ConstruirMapaMedieval_Completo.lua   (lanzador)
      MapaParte1_BaseYCiudad.lua
      MapaParte2_ZonasYVegetacion.lua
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
| `ServerScriptService` | `EstadisticasJugador`, `IAEnemigos`, `Main`, `SistemaCombate`, `SistemaEconomia`, `SistemaMisiones`, `TablonClasificacion` |
| `ServerStorage` | `Espada` (Tool) > `ControlArma`, `HerramientasMapa` > `ConstruirMapaMedieval_Completo`, `MapaParte1_BaseYCiudad`, `MapaParte2_ZonasYVegetacion` |
| `StarterGui` | `FeedbackDano` (20, `IgnoreGuiInset`), `HUDMisionNivel` (5), `MenuJuego` (10), `MenuNPCs` (12), `PanelAtributos` (8, `ZIndexBehavior = Sibling`) — DisplayOrder entre parentesis |
| `StarterPlayerScripts` | `Main`, `ControlEscudo`, `AnimacionEnemigos`, `AnimacionJugadores`, `ReaccionesCombate`, `AmbienteRio` |

`ReplicatedStorage.Remotes` se declara vacia con `$keepUnknowns`; los eventos se crean en runtime con `asegurarRemote` y los ya existentes en Studio se conservan. `Workspace.MapaMedieval` no se declara: queda protegido por omision.

## Sistemas

- **Combate y escudo**: `SistemaCombate` es la unica autoridad. Resuelve ataque con espada, bloqueo con escudo, estamina y mitigacion por `Defensa` de `Perfil`. `ControlEscudo` solo envia `EscudoEstado` y muestra el HUD; no hay `_G` ni remotes duplicados.
- **Escudo (Fase 1, 2026-11-25)**: se alza con **F** (o L2 del mando / boton tactil; el Click Derecho solo con el raton bloqueado en Shift-Lock o primera persona, para no chocar con el giro de camara). Alzarlo cuesta 12 de estamina **una vez** (-1 por nivel de escudo, minimo 6); sostenerlo no gasta nada y la estamina no se regenera mientras esta alzado. Bloquea el **100%** de **un** golpe y se baja solo; enfriamiento de 2.0 s tras bloquear y 1.0 s tras soltarlo o agotar la guardia (2.5 s maximo), -6% por nivel de escudo (minimo 60%). Con el escudo alzado no se ataca. `EscudoFeedback` envia `listoEn`, `cooldownTotal`, `guardiaHasta` (tiempo `GetServerTimeNow`) para la barra del HUD. Causa del bug antiguo: el escudo iba en Click Derecho (el boton con el que Roblox gira la camara) y el servidor drenaba 16 estamina/s mientras estaba alzado.
- **Animaciones de jugador replicadas**: el place usa el nuevo sistema de articulaciones de avatar (las juntas R15 son `AnimationConstraint`, no `Motor6D`). Medido en Studio: cambiar `Attachment0.CFrame` de una `AnimationConstraint` casi no mueve la extremidad (1.4 rad de giro desplazaban la mano 0.1 studs), por eso los brazos no se movian y el escudo "flotaba". `AnimacionJugador` aplica ahora la rotacion sobre `Transform` en `RunService.PreSimulation`, justo despues del Animator (`Transform = extra * TransformDelAnimator`, reutilizando el ultimo valor del Animator si no reescribe la junta para que no se acumule); en `Motor6D` sigue usando `C0`. `anularAnimador(personaje, fuente, junta, peso)` atenua la animacion de reposo/andar en una junta (la usa el brazo del escudo en guardia). Guardia del escudo: hombro 0.45 rad, giro -0.75, codo 0.85 (calculado con la cinematica del rig: la mano queda delante del pecho) y el asa `AsaMano` del escudo se coloca exactamente en la palma; en reposo el escudo vuelve al antebrazo. El giro de cintura/cadera de los tajos se atenua (x0.55 / x0.4, unos 30 grados maximo). `AnimacionCombate` (Shared, solo cliente) contiene las poses: los tajos de espada (ver "Espada y tajos") con sonido `swordslash`, guardia del escudo con muelle y retroceso + chispas + sonido metalico (`rbxassetid://9119072660`) al bloquear. El jugador local se anima al instante desde `ControlArma`/`ControlEscudo`; `SistemaCombate` publica en atributos del Player `AnimTajo` (Vector2 seq, variante, tras validar el remote `AnimacionCombate`), `Bloqueando` y `AnimBloqueo`, y `AnimacionJugadores` reproduce las animaciones de los demas jugadores (hasta 220 studs).
- **Espada y tajos (2026-11-25)**: la espada se genera al 68% (`ModelosEquipo.ESCALA_ESPADA`, unos 3.8 studs) y lleva un `Trail` `EstelaEspada` que `AnimacionCombate` enciende solo durante el corte. 4 tajos alternos (diagonal, reves, vertical y estocada) de cuerpo completo: hombro, codo y muneca derechos, contrapeso del brazo izquierdo, cintura, cabeza, giro y zancada de la raiz (`Root`) y flexion de caderas, rodillas y tobillos. La guardia flexiona las rodillas y el bloqueo empuja el cuerpo hacia atras con una onda de choque. `AnimacionCombate.previsualizar(personaje, variante, u)` congela una pose para ajustarla.
- **Reacciones de los enemigos**: `SistemaCombate` envia `ReaccionCombate` (`tipo = "golpe"`) a todos los clientes en cada espadazo, empuja al enemigo (16 studs/s) y lo aturde 0.22 s (el Golem no). `IAEnemigos`, cuando el escudo detiene un golpe, rebota al enemigo, lo aturde 1.1 s (Golem 0.7 s), retrasa su siguiente ataque y envia `tipo = "bloqueado"`. La IA respeta el atributo `AturdidoHasta` (estado `Aturdido`). `ReaccionesCombate` (cliente) muestra, para cualquier tipo de enemigo: destello, tajo luminoso, chispas, fragmentos del color del enemigo, numero de dano, sonido (`rbxassetid://9119747138`) y la sacudida del cuerpo (`AnimadorEnemigos.reaccionar`); al bloquear, estrellas de aturdimiento y tambaleo. El Goblin usa ahora las poses del Bandido (antes no se animaba).
- **Panel de Atributos**: el ScreenGui tenia `ZIndexBehavior.Global` y los textos de cada fila (ZIndex 1) quedaban debajo de la tarjeta (ZIndex 26), por eso no se veia el nombre del atributo. Ahora es `Sibling` y cada texto lleva ZIndex = padre + 1.
- **IA y animacion de enemigos**: `IAEnemigos` detecta Arana, Golem, Lobo y Bandido en `MapaMedieval` y `EnemigosMision` (por nombre o atributo `TipoEnemigo`), cambia las `WeldConstraint` de sus extremidades por `Motor6D` (una sola vez, atributo `RigProcedural`), desancla las piezas y los mueve con `Humanoid:MoveTo` (aggro 35, desaggro 55, regreso al spawn). Los ataques se sincronizan con los atributos `EstadoIA` y `AtaqueSeq`; el dano se pide a `SistemaCombate` mediante `ServerStorage.EventosCombate.DanarJugadorPorEnemigo` (escudo + Defensa). Con `IAControlada = true` el contraataque periodico antiguo de `SistemaCombate` queda inactivo. `AnimacionEnemigos` anima los `Motor6D` en cliente con `AnimadorEnemigos` (sin AnimationIds). `FeedbackDano` (remote `FeedbackDano`) muestra destello rojo de 0.4 s, sonido, sacudida de camara y retroceso con `LinearVelocity`.
- **Menu de NPCs**: `SistemaEconomia` crea `AbrirMenuNPC` / `AccionMenuNPC` y conecta los prompts `HablarHerrero`, `HablarMercader` y `HablarCazador`. `MenuNPCs` es el ScreenGui cliente.
- **Equipo (Espada y Escudo)**: `ModelosEquipo` genera por codigo la espada (`aplicarEspada(tool, nivel)`; el `Handle` es invisible y se conserva, nivel = `Perfil.Afilado`, acabado en 4 tramos 1 / 2-3 / 4-6 / 7+) y el escudo heraldico (`construirEscudo(nivel)`, nivel = `Perfil.NivelEscudo`). `SistemaCombate` entrega la espada al reaparecer, la reconstruye cuando cambia `Afilado`, y suelda el escudo a la mano izquierda con un `Motor6D` `AgarreEscudo` (`EscudoEquipado`; al bloquear solo se enciende su `Highlight` `Resplandor`). Las animaciones de espada y escudo estan descritas en "Animaciones de jugador replicadas" (el golpe se envia al servidor en el instante del tajo, sincronizado con el cooldown de 0.45 s).
- **Bandido**: la cara del modelo antiguo estaba en +Z del `HumanoidRootPart` y no tenia `GiroFrontal`, asi que la IA apuntaba la espalda al jugador. `IAEnemigos` detecta ahora el frente por las piezas de cara (ojos, nariz, hocico, bandana...) y fija `GiroFrontal` (0 o 180); el brazo del arma es el mas cercano al cuchillo y recibe `ConArma` en su `Motor6D`. `AnimadorEnemigos`: guardia con la hoja al frente, tajo por encima del hombro y estocada horizontal, torso con giro maximo de unos 14 grados.
- **Pociones**: `Perfil.Pociones` (DataStore, tope 20). Compra unica (`comprarPocion`, 35 Oro) usada por el catalogo de la Tienda (`MenuJuego`, id `Pocion`; `PocionVida` queda como alias) y por el menu del Mercader (`MenuNPCs`). `UsarPocion` (RemoteEvent) cura 50% de la vida maxima (minimo 60 HP) con validacion en servidor: vivo, con pociones, vida no llena y cooldown de 2 s. HUD: boton bajo ATRIBUTOS y tecla Q, con velo de enfriamiento, destello, sonido y particulas.
- **Constructor del mapa (v13)**: el codigo supera el limite de 200.000 caracteres de `Script.Source`, asi que esta en `MapaParte1_BaseYCiudad` (utilidades, terreno, cordillera, rio, cascada, plaza, puestos, puente, calles, parcelas y tablon) y `MapaParte2_ZonasYVegetacion` (enemigos, zonas, calaveras, vegetacion y secuencia). `ConstruirMapaMedieval_Completo` es el lanzador: concatena ambas fuentes y las ejecuta como un unico bloque. Destruye `Workspace.MapaMedieval` y lo reconstruye (unos 8 s); **mueve** (no destruye) a `ServerStorage.MapaAnterior_Backup` los NPC y `EnemigosMision` anteriores. Ejecutar solo de forma intencionada desde el Command Bar en modo Edit:
  `loadstring(game.ServerStorage.HerramientasMapa.ConstruirMapaMedieval_Completo.Source)()`
- **Mapa v13 (Fase 2)**: ejes +X este, -Z norte.
  - *Terreno*: Terrain de 1760 x 1760 studs escrito con `WriteVoxelChannels` (solido + agua en el mismo voxel para orillas suaves); suelo de hierba con decoracion en y = 0. Medido en Studio: la superficie queda en `y0 + ocupacion * 4 + 2`, asi que la ocupacion se calcula con medio voxel menos (`MEDIO_VOXEL`); sin esa correccion el suelo quedaba 2 studs alto y enterraba bancos, setos, losas y plataformas. Bajo plaza, calles, parcelas y puestos el terreno es adoquin/tierra (la hierba decorativa asomaba por las losas), pintado con `FillBlock` en y -6..-2 (`FillCylinder` llena el voxel superior entero y volvia a subir el suelo; los circulos se hacen con 4 cuadrados girados). Muros invisibles en +-700.
  - *Cordillera perimetral*: superelipse (exponente 6) con pie en r = 640; ruido "ridged" de 5 octavas (picos hasta ~230 studs), nieve por encima de ~150, roca/pizarra en pendientes, colinas al pie, ~340 rocas y ~150 pinos en las faldas. Se eliminaron las montanas interiores.
  - *Rio*: polilinea con meandros (`RIO.puntos`) de la cascada (60, -640) al desfiladero sur; agua de Terrain a y = -1.5, 7.5 de profundidad, orillas en talud de 9 studs con barro/arena, tramo recto y estrecho en z -40..40 bajo el puente de piedra (x = 70). Juncos con espadanas, nenufares con flor, rocas, pasaderas (z = -300), tronco caido (z = -205), embarcadero con barca (z = 160), 18 peces (trucha, carpa, perca, salmon) y sonidos de agua.
  - *Cascada*: macizo rocoso con canal superior a y = 45.5 y cortina en abanico (16 a 26 studs) con chorros animados, particulas de caida, niebla y salpicaduras, espuma en la poza y sonido (`rbxassetid://9116496581`). Un sendero de tierra llega desde la Calle Norte hasta la orilla oeste de la poza (0, -598).
  - *Ciudad*: plaza de radio 34 en (-160, 0) con Herreria (NO), Mercader (NE), Cazador (SO) y el Tablon de los Heroes con pozo (SE) a su alrededor, farolas y jardineras.
  - *Tablon de los Heroes*: pizarra `TablonPlaza.PizarraClasificacion` (cara +Z hacia la plaza) con marco, fronton, tejadillo y farolillos; avisos en la cara trasera. `TablonClasificacion` (ServerScriptService) dibuja en ella los 8 jugadores de mas nivel (medalla, retrato `rbxthumb`, nombre, nivel y punto verde si estan en linea). Mezcla el `OrderedDataStore` `ClasificacionNivel_v1` (valor `Nivel * 100000 + XP`; se escribe al subir de nivel, cada 2 min y al salir; se lee cada minuto) con los jugadores conectados en vivo. En Studio sin acceso a APIs avisa una vez y muestra solo a los conectados. Calles peatonales de losas en cruz (la Calle Mayor llega al puente) y dos travesias (z = +-120). 54 parcelas vacias y niveladas (`MapaMedieval.Parcelas.Parcela_NN`, atributos `Numero`, `Uso` sugerido, `Ancho`, `Fondo`, `Libre`; `Suelo` es el solar y su -Z local mira a la calle).
  - *Zonas*: Lobos y savia (NO, -500, -500), Golems + Cuarzo fusionados (NE, 520, -520), Goblins (SO, -525, 525), Bandidos (SE, 525, 525) y Aranas (E, 562, 30), unidas por caminos de tierra. Golems: 3 golems junto a "nidos" de roca con vetas y cristales de cuarzo integrados (`VetaCuarzo_N`, `TipoRecurso = "Cuarzo"`), geoda central, arco de roca y pilares; `SistemaEconomia` busca el cuarzo en `ZonaGolems` y en la antigua `ZonaCuarzo`. Goblins: campamento nuevo con empalizada de troncos afilados, torres de vigia, puerta con craneo, barricadas de pinchos, 5 chozas de paja (la del jefe con cuernos), caldero con guiso burbujeante, totem, secadero, botin, jaula, antorchas y setas. Los 10 arboles del antiguo puesto del Cazador se reparten entre Goblins y Bandidos.
  - `AmbienteRio` (cliente) anima los peces y los chorros de la cascada; no se anima nada a mas de 160 / 320 studs.
  - Piezas: 24.548 (antes 54.472, de ellas 41.331 de vegetacion).
- **Rebirth**: retirado de la UI. No hay Script ni ScreenGui mapeados; los remotes antiguos permanecen en Studio pero sin uso.

## Verificacion de sincronizacion

Los 19 scripts mapeados se comparan byte-a-byte (hash Lua `h=(h*31+byte)%2147483647`) entre disco y Studio. El 2026-11-24, tras corregir el nombre de `AnimacionEnemigos.client.luau` (antes el `$path` apuntaba a `AnimacionEnemigos.luau`, que no existia), se reinicio `argon serve --host localhost --port 8000` y se sincronizaron los 19 scripts: todos coinciden. Los nuevos: `ConfigEnemigos` `3847|1908556813`, `AnimadorEnemigos` `12818|1968602411`, `IAEnemigos` `36041|1236383164`, `AnimacionEnemigos` `2760|1919782424`, `FeedbackDano` `10037|1642618793`; `SistemaCombate` paso a `23233|98522452`. Los archivos con CRLF se escriben en Studio reconstruyendo `\\r\\n` explicitamente, porque asignar el texto directamente normaliza los saltos a LF y cambia el hash.

Prueba de ejecucion en Studio (Play, servidor + cliente): 14 enemigos con tag `EnemigoIA`, 131 `Motor6D` creados, `ServerStorage.EventosCombate.DanarJugadorPorEnemigo` disponible, remoto `FeedbackDano` en `ReplicatedStorage.Remotes`, `FeedbackDano` en `PlayerGui` y `AnimacionEnemigos` corriendo en `PlayerScripts`. Unico mensaje en consola fue el aviso ya conocido de `DataStoreService` al ejecutar dentro de Studio. Se detuvo la prueba y Studio guardo la version 94 del place; Argon sigue sirviendo en `localhost:8000`.

Version 85 (registro previo): se eliminaron un ScreenGui `MenuNPCs` vacio duplicado y la carpeta obsoleta `Workspace.RecursosNodos` con 12 nodos viejos que ya no usa ningun sistema; los 6 `NodoSavia` dentro de los arboles del mapa si se conservan. `MenuNPCs.client.lua` y `ControlEscudo.client.lua` se guardaron con LF en disco porque Argon los crea con ese formato (`ignore_line_endings = true`).

Sincronizacion del 2026-11-25: los scripts modificados (ModelosEquipo `18482|759331334`, AnimacionJugador `4445|255965695`, AnimadorEnemigos `13889|596615181`, ControlArma `5798|1469949204`, ControlEscudo `9088|702711503`, SistemaCombate `24678|661926712`, SistemaEconomia `28426|581237687`, EstadisticasJugador `11390|1147317546`, IAEnemigos `37878|2106232310`, HUDMisionNivel `23198|38535174`, ConstruirMapaMedieval_Completo `153632|2147219952`) coinciden byte a byte con Studio. Se elimino de `ServerScriptService` un segundo `IAEnemigos` obsoleto (34866 bytes) que corria en paralelo con el vigente. Prueba en Play: rig de los 4 Bandidos con `GiroFrontal=0` y `ConArma` en el brazo derecho, el Bandido mira al jugador (producto escalar 1.00) y ataca de frente; `UsarPocion` cura +60 HP, descuenta 1 y rechaza el segundo uso por cooldown. `ConfigEnemigos`, `AnimacionEnemigos` y `FeedbackDano` solo difieren de Studio en CRLF/LF (no se tocaron).

Sincronizacion Fase 1 (2026-11-25): Argon no estaba en ejecucion, asi que los scripts se escribieron en Studio directamente (servidor HTTP local temporal + `execute_luau`) y se verificaron con el mismo hash: `AnimacionCombate` `13646|1913102521` (nuevo), `AnimacionJugador` `5404|221536275`, `AnimacionJugadores` `3494|1796894414` (nuevo), `ControlArma` `3099|1018315356`, `ControlEscudo` `9376|1737917589`, `HUDMisionNivel` `22464|2126868703`, `PanelAtributos` `8836|910258276`, `IAEnemigos` `37841|976070388` (CRLF), `SistemaCombate` `28010|1363471146`, `SistemaEconomia` `29030|1953410429`. Prueba en Play: F alza el escudo (estamina 110 -> 98 y se mantiene), se baja solo a los 2.5 s; golpe de Bandido con escudo = 0 de dano y escudo bajado, segundo golpe = 14 de dano; re-alzar durante el enfriamiento se rechaza ("RECARGANDO 0.6s"); arrastrar con Click Derecho no alza el escudo ni gasta estamina; el tajo rota el hombro derecho (1.11 rad) y publica `AnimTajo`; el panel de atributos muestra los nombres y +1 Fuerza sube 10 -> 13. Studio guardo la version 114.

Sincronizacion Fase 2 (2026-11-25): mismo metodo (servidor HTTP local temporal + `execute_luau`). Coinciden byte a byte: `ModelosEquipo` `20078|1922494164`, `AnimacionJugador` `6224|1728693674`, `AnimacionCombate` `19950|1339875558`, `AnimadorEnemigos` `16967|632251604`, `ReaccionesCombate` `11960|683271583` (nuevo), `AmbienteRio` `5167|604286915` (nuevo), `SistemaCombate` `29950|1723063325`, `IAEnemigos` `39774|905472261`, `SistemaEconomia` `29162|817450029`, `ConstruirMapaMedieval_Completo` `1313|20986494`, `MapaParte1_BaseYCiudad` `140924|1101921533` (nuevo), `MapaParte2_ZonasYVegetacion` `73637|600044217` (nuevo). Mapa v13 reconstruido en Edit (7-8 s, 24.548 piezas). Prueba en Play: el jugador aparece en la plaza, 20 enemigos con tag `EnemigoIA` (3 golems, 4 goblins, 5 lobos, 4 aranas, 4 bandidos), nodos de recoleccion Tela 14 / Cuarzo 9 / Savia 6, prompts de los 3 NPC, peces y chorros de la cascada animados en el cliente; espadazo a un Bandido con numero de dano, destello y tajo luminoso; golpe bloqueado con el Bandido aturdido 1.1 s y estrellas. Consola sin errores (solo los avisos de DataStore en Studio). Studio guardo la version 123. La version 117 es el ultimo guardado con el mapa v12 (restaurable desde el historial de versiones). En `ServerStorage.MapaAnterior_Backup` se conservan los NPC y `EnemigosMision` del mapa v12 (sufijo `_1795618308_N`); las copias generadas por las reconstrucciones de prueba de v13 se borraron.

Correcciones del 2026-11-25 (tarde): coinciden byte a byte `AnimacionCombate` `21387|153987611`, `AnimacionJugador` `8927|91067305`, `TablonClasificacion` `13117|1203709245` (nuevo), `MapaParte1_BaseYCiudad` `143832|451908036` y `MapaParte2_ZonasYVegetacion` `74213|1225945830`. Mapa reconstruido: el terreno mide y = 0.00 en plaza, calles, puestos, Goblins y Bandidos. Prueba en Play: en guardia la mano queda en (-0.07, 0.32, -1.55) respecto al torso y el asa del escudo a 0.00 studs de la palma; los tajos giran el torso unos 30 grados como maximo; el tablon muestra al jugador conectado y se actualiza al subir de nivel. Studio guardo la version 130.

## Backups

| Archivo | Fecha |
|---|---|
| `C:\Users\anxov\Documents\RobloxBackups\MI_JUEGO_preArgon_20261124.rbxl` | 2026-11-24 12:47:26 |
| `C:\Users\anxov\Documents\RobloxBackups\historial\MI_JUEGO_copia_OLD_20261124.rbxl` | 2026-11-24 10:09:39 |

No hay copias `.rbxl` dentro del repositorio.

## Historico

Las fases 1a/2 de la migracion Argon, los duplicados resueltos y el inventario original se conservan en el historial de Git de este archivo.
