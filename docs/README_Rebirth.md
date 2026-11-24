# Sistema de Rebirth — MI JUEGO

Implementado directamente en Roblox Studio (place `MI JUEGO`, placeId `129075104324994`).
El mapa `Workspace.MapaMedieval`, los remotes existentes y los datos guardados **no se
modificaron ni se borraron**.

## Que hay en Studio

| Servicio | Objeto | Tipo |
|---|---|---|
| ReplicatedStorage | `Remotes.SolicitarRebirth` | RemoteEvent (cliente → servidor) |
| ReplicatedStorage | `Remotes.PedirEstadoRebirth` | RemoteEvent (cliente pide estado) |
| ReplicatedStorage | `Remotes.EstadoRebirth` | RemoteEvent (servidor → cliente) |
| ReplicatedStorage | `Remotes.RebirthCompletado` | RemoteEvent (servidor → cliente) |
| ServerScriptService | `SistemaRebirth` | Script |
| StarterGui | `PanelRebirth` | ScreenGui (`ResetOnSpawn = false`, `DisplayOrder = 10`) |
| StarterGui | `PanelRebirth.PanelRebirth` | LocalScript |

Ademas, en `ServerScriptService.EstadisticasJugador` se anadio **una sola linea** al final
de `cargar()`:

```lua
player:SetAttribute("DatosCargados", true)
```

Sirve para que el multiplicador de Oro/XP se conecte despues de que el DataStore haya
aplicado los valores del jugador y no multiplique el oro cargado.

## Reglas implementadas

- **Coste escalable:** `1000 * 1.6 ^ rebirths` → 1.000 / 1.600 / 2.560 / 4.096...
- **Multiplicador:** `1 + 0.25 * rebirths`, con tope `x25` (+25% de Oro y XP por Rebirth).
- **Se reinicia:** Nivel → 1, XP → 0, Fuerza → 10, Estamina/Defensa/Afilado → 1,
  Savia/Cuarzo/Tela → 0.
- **Se conserva:** Oro sobrante (solo se cobra el coste), misiones
  (`MisionMercader`/`MisionCazador`), `PaseReclamado` y el contador de Rebirths.
- **Validacion:** todo se comprueba en servidor; el cliente solo envia la solicitud.
  Hay enfriamiento de 4 s por jugador y confirmacion de dos clics en la interfaz.
- **Vida:** tras renacer se cura al maximo (Nivel 1 = 100 de vida).

## DataStore

- DataStore propio: `RebirthsJugador_v1`, clave `jugador_<UserId>`, formato
  `{ rebirths = n, actualizado = os.time() }`.
- Se guarda al renacer, en `PlayerRemoving` y en `BindToClose`, siempre con `pcall`.
- **Importante:** si la carga inicial falla, el sistema **no escribe** para no
  sobrescribir un contador real. En ese caso el Rebirth funciona solo en memoria y
  aparece un aviso en Output.
- Los datos existentes (Nivel, Oro, Fuerza, XP, Perfil) siguen guardandose en
  `EstadisticasJugador` (`EstadisticasJugador_v1`), sin cambios.

### Studio sin acceso a API

Ahora mismo Studio devuelve:

```
DataStoreService: StudioAccessToApisNotAllowed
```

Eso es normal en Play dentro de Studio. Para probar la persistencia en Studio:
**Home > Game Settings > Security > Enable Studio Access to API Services**.
En el servidor publicado (y con DataStores habilitados) guarda sin tocar nada.

## Como probar en Play (Output)

1. Pulsa **Play** y abre **View > Output**.
2. Si el DataStore esta habilitado veras:
   `[Rebirth] Cargados 0 Rebirths para <tu usuario>`.
   Si no, veras el aviso de `StudioAccessToApisNotAllowed` (no es un error del sistema).
3. Pulsa el boton **REBIRTH 0** arriba a la derecha (debajo de MENÚ).
4. Si tienes menos de 1.000 de oro, el boton dira `FALTAN X ORO` y no dejara renacer.
5. Con 1.000+ de oro: pulsa **RENACER** y luego **¿SEGURO? OTRA VEZ** (4 s).
6. Deberias ver:
   - banner `¡REBIRTH 1! Multiplicador x1.25`;
   - Nivel 1, XP 0, Fuerza 10, Estamina/Defensa/Afilado 1;
   - Oro = oro anterior − 1.000;
   - coste siguiente 1.600 y multiplicador x1.25 en el panel.
7. Output debe mostrar:
   `[Rebirth] <usuario> renacio: total 1, multiplicador x1.25`.
8. Al salir de Play (con API habilitada):
   `[Rebirth] Guardados 1 Rebirths de <usuario>`.
9. Reaparece (reset del personaje) y comprueba que el panel sigue existiendo **una sola
   vez** y que no se duplican conexiones: `ResetOnSpawn = false`.

## Ajustes rapidos

En `ServerScriptService.SistemaRebirth`, arriba del todo:

```lua
local COSTE_BASE = 1000
local FACTOR_COSTE = 1.6
local MULT_POR_REBIRTH = 0.25
local MULT_MAXIMO = 25
local ENFRIAMIENTO = 4
```

Los atributos del jugador (`Rebirths`, `CosteRebirth`, `MultiplicadorRebirth`) tambien
estan disponibles para que otros sistemas apliquen el multiplicador si lo necesitan.
