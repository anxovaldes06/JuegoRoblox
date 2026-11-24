# HANDOFF PARA GEMINI - HUD, ATRIBUTOS, RECOLECCION Y COMBATE

> **DOCUMENTO HISTORICO — NO APLICAR TAL CUAL.** El JSON de `default.project.json`, las rutas y los fragmentos de codigo de abajo corresponden a una fase anterior. La estructura actual esta en `README.md` y `docs/ESTADO_ACTUAL.md`; la fuente de verdad es `src/` + `default.project.json`. Rebirth ya no existe y el escudo esta integrado en `SistemaCombate`.

Fuente de verdad: C:\Proyectos\src\ (gestionado por Argon).
Todos los archivos fuente estan bajo src/ (gestionado por Argon). El constructor de mapa es src/ServerStorage/HerramientasMapa/ConstruirMapaMedieval_Completo.lua, sincronizado como ModuleScript en ServerStorage.HerramientasMapa.

## PROMPT (copiar tal cual)

```text
Trabaja sobre mi proyecto de Roblox Studio (Workspace.MapaMedieval con PradoOeste, PradoEste, Rio, Plaza en X=-90, Z=0, Puente en X=-22..22, Z=0, Caminos y Vegetacion, ademas de las zonas de Tela, Cuarzo y Savia, los enemigos Arana, Golem y Lobo, y la mecanica ya creada de la zona de bandidos). Regla estricta de codificacion (UTF-8 / charsets): NO uses acentos, tildes ni caracteres especiales en textos visibles de UI, strings, mensajes o nombres en codigo (escribe Nivel, Fuerza, Estamina, Oro, XP, Mision, Tienda, Pase, Ajustes, Audio, Video, Arana, Lobo, Savia, etc. sin tildes ni caracteres raros para evitar problemas de charset). Redisenia la interfaz (HUD) para hacerla mas visual y limpia tipo RPG/anime (esquinas redondeadas, bordes sutiles, buen contraste, barras de XP y Estamina, y paneles claros para Nivel, Fuerza, Estamina, Oro y XP) y elimina por completo cualquier desplegable, boton o seccion de Rebirth que no sirva o este sin uso. Implementa un sistema para que, al subir de nivel, el jugador reciba puntos de atributo y elija en la interfaz que atributo subir (por ejemplo Fuerza, Estamina o Vida) gastando sus puntos con validacion en el servidor mediante RemoteEvent. Anade un menu principal con apartados funcionales de Tienda (comprar objetos/mejoras con Oro), Pase (progreso/recompensas visuales) y Ajustes con sub-apartados de Audio (volumen/sonido) y Video (calidad grafica/iluminacion/camara) que apliquen cambios reales en el cliente. Haz que las zonas de Tela, Cuarzo (solo vetas con cuarzo) y Savia (solo arboles con savia colgando) permitan recolectar recursos presionando la tecla E (otorgando el recurso, XP/Oro, actualizando misiones si aplica y reapareciendo tras un cooldown) y haz que golpear enemigos (Arana, Golem, Lobo y demas enemigos tipo bandido) funcione al hacer Click siguiendo la logica de la zona de bandidos, aplicando dano basado en Fuerza en el servidor, actualizando vida y otorgando recompensas y reaparicion al derrotarlos. Evita duplicar eventos, valida lo importante en el servidor y entrega el codigo completo en Luau listo para Roblox Studio sin cortar.
```

## ARCHIVOS A MODIFICAR / CREAR / ELIMINAR

- MODIFICAR: default.project.json (quitar PanelRebirth, anadir PanelAtributos y remotes nuevos, arreglar ruta Hello).
- MODIFICAR: src/Server/EstadisticasJugador.server.lua (PuntosAtributo, Vida, validacion de gasto).
- MODIFICAR: src/Server/SistemaMisiones.server.lua (generalizar bandidos y anadir Recolectar).
- MODIFICAR: src/Server/SistemaCombate.server.lua (incluir zonas del mapa y AtacarEnemigo).
- MODIFICAR: src/Server/SistemaEconomia.server.lua (ASCII y catalogo).
- MODIFICAR: src/Server/Espada/ControlArma.client.lua (clic izquierdo -> AtacarEnemigo).
- MODIFICAR: src/Gui/HUDMisionNivel/HUDMisionNivel.client.lua (rediseno visual ASCII).
- MODIFICAR: src/Gui/MenuJuego/MenuJuego.client.lua (anadir Ajustes > Audio/Video).
- CREAR: src/Gui/PanelAtributos/PanelAtributos.client.lua (Fuerza/Estamina/Vida).
- ELIMINAR: src/Gui/PanelRebirth/PanelRebirth.client.lua y su entrada en el JSON.
- ELIMINAR (opcional): src/Server/SistemaRebirth.server.lua y sus 4 remotes si se quiere borrar Rebirth tambien del servidor.
- MODIFICAR: src/ServerStorage/HerramientasMapa/ConstruirMapaMedieval_Completo.lua (nombres visibles sin tildes).

REMOTES NUEVOS: GastarPuntoAtributo, EstadoAtributos, Recolectar, AtacarEnemigo.
REGLA: todo el codigo entregado debe ser Luau completo, sin cortar, con strings/nombres solo ASCII.

---

## ARCHIVO: default.project.json

```json
{
  "name": "MI JUEGO",
  "tree": {
    "$className": "DataModel",

    "ReplicatedStorage": {
      "$className": "ReplicatedStorage",
      "$keepUnknowns": true,
      "Hello": {
        "$path": "src/Shared/Hello.luau"
      },
      "Remotes": {
        "$className": "Folder",
        "$keepUnknowns": true
      }
    },

    "ServerScriptService": {
      "$className": "ServerScriptService",
      "$keepUnknowns": true,
      "Main": {
        "$path": "src/Server/Main.server.luau"
      },
      "SistemaRebirth": {
        "$path": "src/Server/SistemaRebirth.server.lua"
      },
      "EstadisticasJugador": {
        "$path": "src/Server/EstadisticasJugador.server.lua"
      },
      "SistemaMisiones": {
        "$path": "src/Server/SistemaMisiones.server.lua"
      },
      "SistemaCombate": {
        "$path": "src/Server/SistemaCombate.server.lua"
      },
      "SistemaEconomia": {
        "$path": "src/Server/SistemaEconomia.server.lua"
      }
    },

    "StarterPlayer": {
      "$className": "StarterPlayer",
      "$keepUnknowns": true,
      "StarterPlayerScripts": {
        "$className": "StarterPlayerScripts",
        "$keepUnknowns": true,
        "Main": {
          "$path": "src/Client/Main.client.luau"
        }
      }
    },

    "StarterGui": {
      "$className": "StarterGui",
      "$keepUnknowns": true,
      "PanelRebirth": {
        "$className": "ScreenGui",
        "$properties": {
          "ResetOnSpawn": false,
          "DisplayOrder": 10
        },
        "PanelRebirth": {
          "$path": "src/Gui/PanelRebirth/PanelRebirth.client.lua"
        }
      },
      "HUDMisionNivel": {
        "$className": "ScreenGui",
        "$properties": {
          "ResetOnSpawn": false,
          "DisplayOrder": 5
        },
        "HUDMisionNivel": {
          "$path": "src/Gui/HUDMisionNivel/HUDMisionNivel.client.lua"
        }
      },
      "MenuJuego": {
        "$className": "ScreenGui",
        "$properties": {
          "ResetOnSpawn": false,
          "DisplayOrder": 5
        },
        "MenuJuego": {
          "$path": "src/Gui/MenuJuego/MenuJuego.client.lua"
        }
      }
    },

    "ServerStorage": {
      "$className": "ServerStorage",
      "$keepUnknowns": true,
      "HerramientasMapa": {
        "$className": "Folder",
        "$keepUnknowns": true,
        "ConstruirMapaMedieval_Completo": {
          "$path": "src/ServerStorage/HerramientasMapa/ConstruirMapaMedieval_Completo.lua"
        }
      },
      "Espada": {
        "$className": "Tool",
        "$keepUnknowns": true,
        "ControlArma": {
          "$path": "src/Server/Espada/ControlArma.client.lua"
        }
      }
    }
  }
}

```

---

## ARCHIVO: src/Server/EstadisticasJugador.server.lua

```luau
--!strict
-- Estadisticas del jugador: leaderstats, guardado en DataStore, subida de nivel y vida maxima.

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SubirNivel = Remotes:WaitForChild("SubirNivel") :: RemoteEvent

local store = DataStoreService:GetDataStore("EstadisticasJugador_v1")

local VALORES_POR_DEFECTO = { Nivel = 1, Oro = 100, Fuerza = 10, XP = 0 }

-- Valores que no deben salir en la lista de jugadores pero si se guardan.
local PERFIL_POR_DEFECTO = {
	Estamina = 1,
	Defensa = 1,
	Afilado = 1,
	Savia = 0,
	Cuarzo = 0,
	Tela = 0,
	MisionMercader = 5,
	MisionCazador = 5,
	PaseReclamado = 0,
}

local function vidaMaxima(nivel: number): number
	return 100 + (nivel - 1) * 20
end

local function clave(player: Player): string
	return "jugador_" .. player.UserId
end

local function aplicarVida(player: Player, curar: boolean)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local nivel = player:FindFirstChild("leaderstats") and player.leaderstats:FindFirstChild("Nivel")
	if not humanoid or not nivel then
		return
	end
	local maximo = vidaMaxima(nivel.Value)
	humanoid.MaxHealth = maximo
	if curar or humanoid.Health <= 0 then
		humanoid.Health = maximo
	else
		humanoid.Health = math.min(humanoid.Health, maximo)
	end
end

local function cargar(player: Player, stats: Folder, perfil: Folder)
	local ok, datos = pcall(function()
		return store:GetAsync(clave(player))
	end)
	if ok and type(datos) == "table" then
		-- Compatibilidad con el formato plano anterior (sin sub-tabla leaderstats).
		local guardadosStats = if type(datos.leaderstats) == "table" then datos.leaderstats else datos
		local guardadosPerfil = if type(datos.perfil) == "table" then datos.perfil else {}

		for nombre, _ in pairs(VALORES_POR_DEFECTO) do
			local obj = stats:FindFirstChild(nombre)
			if obj and type(guardadosStats[nombre]) == "number" then
				obj.Value = guardadosStats[nombre]
			end
		end
		for nombre, _ in pairs(PERFIL_POR_DEFECTO) do
			local obj = perfil:FindFirstChild(nombre)
			if obj and type(guardadosPerfil[nombre]) == "number" then
				obj.Value = guardadosPerfil[nombre]
			end
		end
	elseif not ok then
		warn("[EstadisticasJugador] no se pudo cargar " .. player.Name .. ": " .. tostring(datos))
	end

	local mm = perfil:FindFirstChild("MisionMercader") :: IntValue?
	local mc = perfil:FindFirstChild("MisionCazador") :: IntValue?
	if mm then mm.Value = math.clamp(mm.Value, 5, 50) end
	if mc then mc.Value = math.clamp(mc.Value, 5, 50) end

	-- Marca para que otros sistemas (Rebirth) sepan que la carga ya termino.
	player:SetAttribute("DatosCargados", true)
end

local function recogerValores(contenedor: Instance, valores: { [string]: number }, destino: { [string]: number })
	for nombre, defecto in pairs(valores) do
		local obj = contenedor:FindFirstChild(nombre)
		destino[nombre] = if obj and obj:IsA("IntValue") then obj.Value else defecto
	end
end

local function guardar(player: Player)
	local stats = player:FindFirstChild("leaderstats")
	local perfil = player:FindFirstChild("Perfil")
	if not stats and not perfil then
		return
	end
	local datos: any = { leaderstats = {}, perfil = {} }
	if stats then
		recogerValores(stats, VALORES_POR_DEFECTO, datos.leaderstats)
	end
	if perfil then
		recogerValores(perfil, PERFIL_POR_DEFECTO, datos.perfil)
	end
	local ok, err = pcall(function()
		store:SetAsync(clave(player), datos)
	end)
	if not ok then
		warn("[EstadisticasJugador] no se pudo guardar " .. player.Name .. ": " .. tostring(err))
	end
end

-- Subir el XP dispara XP.Changed otra vez; sin esta proteccion el bucle anidado
-- regalaba niveles y Fuerza de mas en las subidas multiples.
local procesandoXP: { [Player]: boolean } = {}

local function subirNiveles(player: Player, stats: Folder)
	if procesandoXP[player] then
		return
	end
	procesandoXP[player] = true

	local nivel = stats.Nivel :: IntValue
	local xp = stats.XP :: IntValue
	local fuerza = stats.Fuerza :: IntValue

	local subio = false
	while xp.Value >= nivel.Value * 100 do
		xp.Value -= nivel.Value * 100
		nivel.Value += 1
		fuerza.Value += 5
		subio = true
	end

	procesandoXP[player] = nil

	if subio then
		aplicarVida(player, true)
		SubirNivel:FireClient(player, nivel.Value)
	end
end

local function crearEstadisticas(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"

	local creados: { [string]: IntValue } = {}
	for nombre, defecto in pairs(VALORES_POR_DEFECTO) do
		local valor = Instance.new("IntValue")
		valor.Name = nombre
		valor.Value = defecto
		valor.Parent = stats
		creados[nombre] = valor
	end

	local perfil = Instance.new("Folder")
	perfil.Name = "Perfil"
	for nombre, defecto in pairs(PERFIL_POR_DEFECTO) do
		local valor = Instance.new("IntValue")
		valor.Name = nombre
		valor.Value = defecto
		valor.Parent = perfil
	end

	stats.Parent = player
	perfil.Parent = player
	cargar(player, stats, perfil)

	local nivel = creados.Nivel
	local xp = creados.XP

	xp.Changed:Connect(function()
		subirNiveles(player, stats)
	end)
	nivel.Changed:Connect(function()
		aplicarVida(player, true)
	end)
end

local function alEntrar(player: Player)
	crearEstadisticas(player)
	aplicarVida(player, true)
end

local function alAparecer(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid then
		return
	end
	aplicarVida(player, true)
	humanoid.Died:Connect(function()
		-- al reaparecer se vuelve a curar al maximo
		task.delay(3.5, function()
			if player.Character then
				aplicarVida(player, true)
			end
		end)
	end)
end

Players.PlayerAdded:Connect(function(player)
	alEntrar(player)
	player.CharacterAdded:Connect(function(character)
		alAparecer(player, character)
	end)
	if player.Character then
		alAparecer(player, player.Character)
	end
end)

Players.PlayerRemoving:Connect(function(player)
	procesandoXP[player] = nil
	guardar(player)
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		guardar(player)
	end
	task.wait(1)
end)

-- Guardado automatico: si el servidor se cae, se pierde como maximo lo de los ultimos 3 minutos.
task.spawn(function()
	while true do
		task.wait(180)
		for _, player in ipairs(Players:GetPlayers()) do
			task.spawn(guardar, player)
		end
	end
end)

```

---

## ARCHIVO: src/Server/SistemaMisiones.server.lua

```luau
--!strict
-- Misiones del Mercader (suministros) y del Cazador (bandidos), con recompensas y respawns.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AceptarMision = Remotes:WaitForChild("AceptarMision") :: RemoteEvent
local EntregarMision = Remotes:WaitForChild("EntregarMision") :: RemoteEvent
local ProgresoActualizado = Remotes:WaitForChild("ProgresoActualizado") :: RemoteEvent

local META_INICIAL = 5
local META_MAXIMA = 50
local PASO_META = 5
local XP_BANDIDO = 40
local ORO_BANDIDO = 35
local ESPERA_SUMINISTRO = 15
local ESPERA_BANDIDO = 10
local DANO_POR_DEFECTO = 10
local ENFRIAMIENTO_GOLPE = 0.45

-- Recompensas escaladas con el objetivo de la mision (5, 10, ... 50).
local function recompensaMercader(meta: number): (number, number)
	return 60 + meta * 12, 40 + meta * 8
end

local function recompensaCazador(meta: number): (number, number)
	return 50 + meta * 10, 35 + meta * 7
end

local carpetaSuministros = Workspace:WaitForChild("SuministrosMision")
local carpetaEnemigos = Workspace:WaitForChild("EnemigosMision")
local npcMercader = Workspace:WaitForChild("NPC_Mercader")
local npcCazador = Workspace:WaitForChild("NPC_Cazador")

type EstadoMision = { estado: string, progreso: number }
type EstadoJugador = { mercader: EstadoMision, cazador: EstadoMision, ultima: string }
local estados: { [Player]: EstadoJugador } = {}

local function estadoDe(player: Player)
	local e = estados[player]
	if not e then
		e = {
			mercader = { estado = "inactiva", progreso = 0 },
			cazador = { estado = "inactiva", progreso = 0 },
			ultima = "",
		}
		estados[player] = e
	end
	return e
end

local function stat(player: Player, nombre: string): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	return stats and stats:FindFirstChild(nombre) :: IntValue?
end

local function objetivo(player: Player, rama: string): number
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(rama)
	return if v and v:IsA("IntValue") then math.clamp(v.Value, META_INICIAL, META_MAXIMA) else META_INICIAL
end

local function avanzarObjetivo(player: Player, rama: string)
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(rama)
	if v and v:IsA("IntValue") then
		v.Value = math.min(META_MAXIMA, v.Value + PASO_META)
	end
end

local function sumar(player: Player, nombre: string, cantidad: number)
	local valor = stat(player, nombre)
	if valor then
		valor.Value += cantidad
	end
end

local function enviarProgreso(player: Player, mensaje: string?)
	local e = estadoDe(player)
	local mision: string? = nil
	local titulo = ""
	local progreso = 0
	local meta = 0

	-- Con dos misiones activas se muestra la que el jugador tocÃ³ por Ãºltima vez.
	local principal = e.ultima
	if e[principal :: any] and e[principal :: any].estado ~= "activa" then
		principal = ""
	end
	if principal == "" then
		if e.mercader.estado == "activa" then
			principal = "mercader"
		elseif e.cazador.estado == "activa" then
			principal = "cazador"
		end
	end

	if principal == "mercader" then
		mision, titulo, progreso, meta = "Mercader", "Recoger suministros", e.mercader.progreso, objetivo(player, "MisionMercader")
	elseif principal == "cazador" then
		mision, titulo, progreso, meta = "Cazador", "Cazar bandidos", e.cazador.progreso, objetivo(player, "MisionCazador")
	end

	ProgresoActualizado:FireClient(player, {
		mision = mision,
		titulo = titulo,
		progreso = progreso,
		meta = meta,
		mensaje = mensaje or "",
	})
end

local function cercaDe(player: Player, posicion: Vector3, radio: number): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.Position - posicion).Magnitude <= radio
end

--------------------------------------------------------------------------------
-- Misiones
--------------------------------------------------------------------------------

local function hablarMercader(player: Player)
	local e = estadoDe(player)
	local st = e.mercader
	local meta = objetivo(player, "MisionMercader")
	e.ultima = "mercader"
	if st.estado == "activa" then
		if st.progreso >= meta then
			st.estado = "completada"
			local oro, xp = recompensaMercader(meta)
			sumar(player, "Oro", oro)
			sumar(player, "XP", xp)
			avanzarObjetivo(player, "MisionMercader")
			enviarProgreso(player, string.format("Â¡MisiÃ³n entregada! +%d Oro y +%d XP Â· prÃ³xima meta %d", oro, xp, objetivo(player, "MisionMercader")))
		else
			enviarProgreso(player, string.format("Te faltan %d suministros.", meta - st.progreso))
		end
	else
		st.estado = "activa"
		st.progreso = 0
		enviarProgreso(player, string.format("MisiÃ³n aceptada: trae %d suministros al Mercader.", meta))
	end
end

local function hablarCazador(player: Player)
	local e = estadoDe(player)
	local st = e.cazador
	local meta = objetivo(player, "MisionCazador")
	e.ultima = "cazador"
	if st.estado == "activa" then
		if st.progreso >= meta then
			st.estado = "completada"
			local oro, xp = recompensaCazador(meta)
			sumar(player, "Oro", oro)
			sumar(player, "XP", xp)
			avanzarObjetivo(player, "MisionCazador")
			enviarProgreso(player, string.format("Â¡MisiÃ³n entregada! +%d Oro y +%d XP Â· prÃ³xima meta %d", oro, xp, objetivo(player, "MisionCazador")))
		else
			enviarProgreso(player, string.format("Te faltan %d bandidos.", meta - st.progreso))
		end
	else
		st.estado = "activa"
		st.progreso = 0
		enviarProgreso(player, string.format("MisiÃ³n aceptada: caza %d bandidos.", meta))
	end
end

local function conectarPrompt(npc: Model, nombrePrompt: string, accion: (Player) -> ())
	local torso = npc:FindFirstChild("Torso") :: BasePart?
	local prompt = torso and torso:FindFirstChild(nombrePrompt) :: ProximityPrompt?
	if not prompt then
		warn("[SistemaMisiones] falta el ProximityPrompt " .. nombrePrompt .. " en " .. npc.Name)
		return
	end
	prompt.Triggered:Connect(accion)
end

conectarPrompt(npcMercader, "HablarMercader", hablarMercader)
conectarPrompt(npcCazador, "HablarCazador", hablarCazador)

-- Los remotes permiten que el cliente pida la misma acciÃ³n (con comprobaciÃ³n de distancia).
local function solicitarHablar(player: Player, npcId: any)
	if type(npcId) ~= "string" then
		return
	end
	if npcId == "Mercader" and cercaDe(player, npcMercader:GetPivot().Position, 16) then
		hablarMercader(player)
	elseif npcId == "Cazador" and cercaDe(player, npcCazador:GetPivot().Position, 16) then
		hablarCazador(player)
	end
end

AceptarMision.OnServerEvent:Connect(solicitarHablar)
EntregarMision.OnServerEvent:Connect(solicitarHablar)

--------------------------------------------------------------------------------
-- Suministros
--------------------------------------------------------------------------------

local function ocultarSuministro(parte: BasePart)
	parte:SetAttribute("Recogido", true)
	parte.Transparency = 1
	parte.CanTouch = false
	parte.CanQuery = false
	local aviso = parte:FindFirstChild("Aviso")
	if aviso and aviso:IsA("BillboardGui") then
		aviso.Enabled = false
	end
	local luz = parte:FindFirstChildOfClass("PointLight")
	if luz then
		luz.Enabled = false
	end
end

local function restaurarSuministro(parte: BasePart)
	parte:SetAttribute("Recogido", false)
	parte.Transparency = 0
	parte.CanTouch = true
	parte.CanQuery = true
	local aviso = parte:FindFirstChild("Aviso")
	if aviso and aviso:IsA("BillboardGui") then
		aviso.Enabled = true
	end
	local luz = parte:FindFirstChildOfClass("PointLight")
	if luz then
		luz.Enabled = true
	end
end

local function recogerSuministro(player: Player, parte: BasePart)
	if parte:GetAttribute("Recogido") then
		return
	end

	local st = estadoDe(player).mercader
	local meta = objetivo(player, "MisionMercader")
	local cuenta = st.estado == "activa" and st.progreso < meta

	ocultarSuministro(parte)
	task.delay(ESPERA_SUMINISTRO, function()
		if parte.Parent then
			restaurarSuministro(parte)
		end
	end)

	if cuenta then
		st.progreso += 1
		estadoDe(player).ultima = "mercader"
		enviarProgreso(player, string.format("Suministro %d/%d", st.progreso, meta))
	end
end

local function conectarSuministro(parte: BasePart)
	parte:SetAttribute("Recogido", false)
	parte.Touched:Connect(function(hit)
		if parte:GetAttribute("Recogido") then
			return
		end
		local character = hit:FindFirstAncestorOfClass("Model")
		local player = character and Players:GetPlayerFromCharacter(character)
		if player then
			recogerSuministro(player, parte)
		end
	end)
end

for _, parte in ipairs(carpetaSuministros:GetChildren()) do
	if parte:IsA("BasePart") then
		conectarSuministro(parte)
	end
end

--------------------------------------------------------------------------------
-- Bandidos
--------------------------------------------------------------------------------

local golpeReciente: { [Player]: number } = {}

local function ocultarBandido(model: Model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Transparency = 1
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
		elseif d:IsA("BillboardGui") or d:IsA("ProximityPrompt") then
			d.Enabled = false
		end
	end
end

-- Un Humanoid muerto no revive al devolverle vida, asi que cada bandido reaparece
-- como clon nuevo de su prototipo, en el mismo sitio donde estaba.
local prototipos = Instance.new("Folder")
prototipos.Name = "PrototiposBandido"
prototipos.Parent = game:GetService("ServerStorage")

local function claveBandido(model: Model): string
	return model.Name .. "_" .. tostring(model:GetAttribute("Indice") or 0)
end

local function recompensaBandido(player: Player)
	sumar(player, "XP", XP_BANDIDO)
	sumar(player, "Oro", ORO_BANDIDO)

	local st = estadoDe(player).cazador
	local meta = objetivo(player, "MisionCazador")
	local mensaje = string.format("Bandido derrotado: +%d XP y +%d Oro", XP_BANDIDO, ORO_BANDIDO)
	if st.estado == "activa" and st.progreso < meta then
		st.progreso += 1
		estadoDe(player).ultima = "cazador"
		mensaje = string.format("Bandidos %d/%d Â· +%d XP, +%d Oro", st.progreso, meta, XP_BANDIDO, ORO_BANDIDO)
	end
	enviarProgreso(player, mensaje)
end

local function configurarBandido(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local torso = model:FindFirstChild("Torso") :: BasePart?
	if not humanoid or not torso then
		warn("[SistemaMisiones] el bandido no tiene Humanoid o Torso")
		return
	end
	model:SetAttribute("Muerto", false)

	-- Barra de vida del BillboardGui
	local cabeza = model:FindFirstChild("Cabeza")
	local aviso = cabeza and cabeza:FindFirstChild("Vida") :: BillboardGui?
	local relleno = aviso and aviso:FindFirstChild("Marco") and aviso.Marco:FindFirstChild("Relleno") :: Frame?
	if relleno then
		local function actualizarBarra()
			relleno.Size = UDim2.fromScale(math.clamp(humanoid.Health / humanoid.MaxHealth, 0, 1), 1)
		end
		actualizarBarra()
		humanoid.HealthChanged:Connect(actualizarBarra)
	end

	local prompt = torso:FindFirstChild("Atacar") :: ProximityPrompt?
	if prompt then
		prompt.Triggered:Connect(function(player: Player)
			if model:GetAttribute("Muerto") then
				return
			end
			-- Validacion en servidor: el golpe solo cuenta si el jugador esta al alcance real.
			if not cercaDe(player, torso.Position, 12) then
				return
			end
			local ahora = os.clock()
			if ahora - (golpeReciente[player] or 0) < ENFRIAMIENTO_GOLPE then
				return
			end
			golpeReciente[player] = ahora

			local fuerza = stat(player, "Fuerza")
			local dano = if fuerza then fuerza.Value else DANO_POR_DEFECTO
			humanoid.Health = math.max(0, humanoid.Health - dano)
			model:SetAttribute("UltimoAtacante", player.UserId)
			enviarProgreso(player, string.format("Golpe de %d de Fuerza", dano))
		end)
	end

	humanoid.Died:Connect(function()
		if model:GetAttribute("Muerto") then
			return
		end
		model:SetAttribute("Muerto", true)

		local id = model:GetAttribute("UltimoAtacante")
		local atacante = if type(id) == "number" then Players:GetPlayerByUserId(id) else nil
		if atacante then
			recompensaBandido(atacante)
		end

		ocultarBandido(model)
		task.delay(ESPERA_BANDIDO, function()
			local prototipo = prototipos:FindFirstChild(claveBandido(model))
			if not prototipo then
				warn("[SistemaMisiones] falta el prototipo de " .. model.Name)
				return
			end
			local nuevo = prototipo:Clone()
			nuevo.Name = model.Name
			nuevo:PivotTo(model:GetPivot())
			nuevo.Parent = carpetaEnemigos
			model:Destroy()
			configurarBandido(nuevo)
		end)
	end)
end

for _, model in ipairs(carpetaEnemigos:GetChildren()) do
	if model:IsA("Model") then
		local copia = model:Clone()
		copia.Name = claveBandido(model)
		copia:SetAttribute("NombreOriginal", model.Name)
		copia.Parent = prototipos
		configurarBandido(model)
	end
end

--------------------------------------------------------------------------------
-- Ciclo de vida del jugador
--------------------------------------------------------------------------------

local function alEntrarJugador(player: Player)
	if estados[player] then
		return
	end
	estadoDe(player)
	task.delay(1, function()
		if player.Parent then
			enviarProgreso(player)
		end
	end)
end

Players.PlayerAdded:Connect(alEntrarJugador)
for _, jugador in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrarJugador, jugador)
end

Players.PlayerRemoving:Connect(function(player)
	estados[player] = nil
	golpeReciente[player] = nil
end)

```

---

## ARCHIVO: src/Server/SistemaCombate.server.lua

```luau
--!strict
-- Arma inicial, ataque con clic derecho, estamina y dano (Fuerza + nivel de afilado).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AtacarArma = Remotes:WaitForChild("AtacarArma") :: RemoteEvent

local ENFRIAMIENTO = 0.55
local ALCANCE = 13
local COSTE_ESTAMINA = 10
local REGENERACION = 6
local BONO_AFILADO = 4

local plantilla = ServerStorage:WaitForChild("Espada")

local golpeReciente: { [Player]: number } = {}
local estamina: { [Player]: number } = {}

local function valorPerfil(player: Player, nombre: string): number
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function estaminaMaxima(player: Player): number
	return 100 + valorPerfil(player, "Estamina") * 10
end

local function danoDe(player: Player): number
	local stats = player:FindFirstChild("leaderstats")
	local fuerza = stats and stats:FindFirstChild("Fuerza")
	local base = if fuerza and fuerza:IsA("IntValue") then fuerza.Value else 10
	return base + valorPerfil(player, "Afilado") * BONO_AFILADO
end

local function publicarEstamina(player: Player)
	local maximo = estaminaMaxima(player)
	local actual = math.clamp((estamina[player] or maximo), 0, maximo)
	player:SetAttribute("EstaminaActual", math.floor(actual))
	player:SetAttribute("EstaminaMaxima", maximo)
end

local function darArma(player: Player, character: Model)
	local mochila = player:FindFirstChildOfClass("Backpack")
	if not mochila then
		return
	end
	for _, t in ipairs(mochila:GetChildren()) do
		if t:IsA("Tool") and t.Name == plantilla.Name then
			t:Destroy()
		end
	end
	local arma = plantilla:Clone()
	arma.Parent = mochila
	task.defer(function()
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid and arma.Parent == mochila then
			humanoid:EquipTool(arma)
		end
	end)
end

local function buscarObjetivo(player: Player, raiz: BasePart): (Model?, Humanoid?)
	local mirar = raiz.CFrame.LookVector
	local planoMirar = Vector3.new(mirar.X, 0, mirar.Z)
	if planoMirar.Magnitude < 0.01 then
		return nil, nil
	end
	planoMirar = planoMirar.Unit

	local carpeta = workspace:FindFirstChild("EnemigosMision")
	if not carpeta then
		return nil, nil
	end

	local mejor: Model? = nil
	local mejorHumanoide: Humanoid? = nil
	local mejorDistancia = ALCANCE

	for _, modelo in ipairs(carpeta:GetChildren()) do
		if modelo:IsA("Model") and not modelo:GetAttribute("Muerto") then
			local humanoide = modelo:FindFirstChildOfClass("Humanoid")
			local torso = modelo:FindFirstChild("Torso") or modelo:FindFirstChild("HumanoidRootPart")
			if humanoide and humanoide.Health > 0 and torso and torso:IsA("BasePart") then
				local delta = torso.Position - raiz.Position
				local distancia = delta.Magnitude
				local plano = Vector3.new(delta.X, 0, delta.Z)
				if distancia <= ALCANCE and plano.Magnitude > 0.01 and plano.Unit:Dot(planoMirar) > 0.05 and distancia < mejorDistancia then
					mejor = modelo
					mejorHumanoide = humanoide
					mejorDistancia = distancia
				end
			end
		end
	end
	return mejor, mejorHumanoide
end

local function atacar(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local raiz = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not raiz or not raiz:IsA("BasePart") or humanoid.Health <= 0 then
		return
	end
	if not character:FindFirstChild(plantilla.Name) then
		return
	end

	local ahora = os.clock()
	if ahora - (golpeReciente[player] or 0) < ENFRIAMIENTO then
		return
	end
	if (estamina[player] or estaminaMaxima(player)) < COSTE_ESTAMINA then
		return
	end
	golpeReciente[player] = ahora

	local objetivo, humanoideObjetivo = buscarObjetivo(player, raiz)
	if not objetivo or not humanoideObjetivo then
		return
	end

	estamina[player] = (estamina[player] or estaminaMaxima(player)) - COSTE_ESTAMINA
	publicarEstamina(player)

	local dano = danoDe(player)
	objetivo:SetAttribute("UltimoAtacante", player.UserId)
	humanoideObjetivo:TakeDamage(dano)
end

AtacarArma.OnServerEvent:Connect(atacar)

task.spawn(function()
	while true do
		task.wait(0.5)
		for _, player in ipairs(Players:GetPlayers()) do
			local maximo = estaminaMaxima(player)
			local actual = estamina[player] or maximo
			if actual < maximo then
				estamina[player] = math.min(maximo, actual + REGENERACION * 0.5)
				publicarEstamina(player)
			end
		end
	end
end)

local function alEntrar(player: Player)
	player:WaitForChild("Perfil", 10)
	estamina[player] = estaminaMaxima(player)
	publicarEstamina(player)
	player.CharacterAdded:Connect(function(character)
		estamina[player] = estaminaMaxima(player)
		publicarEstamina(player)
		darArma(player, character)
	end)
	if player.Character then
		estamina[player] = estaminaMaxima(player)
		publicarEstamina(player)
		darArma(player, player.Character)
	end
end

Players.PlayerAdded:Connect(alEntrar)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, player)
end

Players.PlayerRemoving:Connect(function(player)
	golpeReciente[player] = nil
	estamina[player] = nil
end)

```

---

## ARCHIVO: src/Server/SistemaEconomia.server.lua

```luau
--!strict
-- Nodos de materiales, tienda del Mercader, afilado del Cazador y pase de batalla.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Aviso = Remotes:WaitForChild("Aviso") :: RemoteEvent
local AbrirTienda = Remotes:WaitForChild("AbrirTienda") :: RemoteEvent
local CatalogoTienda = Remotes:WaitForChild("CatalogoTienda") :: RemoteEvent
local Comprar = Remotes:WaitForChild("Comprar") :: RemoteEvent
local PedirCatalogo = Remotes:WaitForChild("PedirCatalogo") :: RemoteEvent
local PedirPase = Remotes:WaitForChild("PedirPase") :: RemoteEvent
local ReclamarPase = Remotes:WaitForChild("ReclamarPase") :: RemoteEvent
local EstadoPase = Remotes:WaitForChild("EstadoPase") :: RemoteEvent

local ESPERA_NODO = 20
local ALCANCE_NPC = 20

--------------------------------------------------------------------------------
-- Utilidades de perfil
--------------------------------------------------------------------------------

local function perfil(player: Player): Folder?
	return player:FindFirstChild("Perfil") :: Folder?
end

local function valor(player: Player, nombre: string): number
	local p = perfil(player)
	local v = p and p:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function sumarPerfil(player: Player, nombre: string, cantidad: number)
	local p = perfil(player)
	local v = p and p:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		v.Value = math.max(0, v.Value + cantidad)
	end
end

local function valorStat(player: Player, nombre: string): number
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function sumarStat(player: Player, nombre: string, cantidad: number)
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		v.Value = math.max(0, v.Value + cantidad)
	end
end

--------------------------------------------------------------------------------
-- Definicion de la tienda
--------------------------------------------------------------------------------

local function precioEstamina(player: Player): number
	return 60 + (valor(player, "Estamina") - 1) * 45
end

local function precioFuerza(player: Player): number
	return 100 + math.floor((valorStat(player, "Fuerza") - 10) / 5) * 60
end

local function precioDefensa(player: Player): number
	return 80 + (valor(player, "Defensa") - 1) * 50
end

local function precioAfilado(player: Player): number
	return 70 + (valor(player, "Afilado") - 1) * 55
end

local function materialesAfilado(player: Player)
	local nivel = valor(player, "Afilado")
	return {
		{nombre = "Savia", requerido = math.max(1, math.floor(nivel / 2)), tiene = valor(player, "Savia")},
		{nombre = "Cuarzo", requerido = math.max(1, math.floor(nivel / 3)), tiene = valor(player, "Cuarzo")},
		{nombre = "Tela", requerido = math.max(1, math.floor(nivel / 4)), tiene = valor(player, "Tela")},
	}
end

local function puedeConMateriales(player: Player, materiales): boolean
	for _, m in ipairs(materiales) do
		if m.tiene < m.requerido then
			return false
		end
	end
	return true
end

local function catalogo(player: Player, npcId: string)
	local items = {}
	if npcId == "Mercader" then
		local costoE = precioEstamina(player)
		table.insert(items, {
			id = "Estamina",
			nombre = "Estamina",
			detalle = string.format("Nivel %d Â· +10 estamina mÃ¡xima", valor(player, "Estamina")),
			costoOro = costoE,
			materiales = {},
			puede = valorStat(player, "Oro") >= costoE,
		})
		local costoF = precioFuerza(player)
		table.insert(items, {
			id = "Fuerza",
			nombre = "Fuerza",
			detalle = string.format("Fuerza %d Â· +5 por compra", valorStat(player, "Fuerza")),
			costoOro = costoF,
			materiales = {},
			puede = valorStat(player, "Oro") >= costoF,
		})
		local costoD = precioDefensa(player)
		table.insert(items, {
			id = "Defensa",
			nombre = "Defensa",
			detalle = string.format("Defensa %d Â· +1 por compra", valor(player, "Defensa")),
			costoOro = costoD,
			materiales = {},
			puede = valorStat(player, "Oro") >= costoD,
		})
	elseif npcId == "Cazador" then
		local costoA = precioAfilado(player)
		local mats = materialesAfilado(player)
		table.insert(items, {
			id = "Afilado",
			nombre = "Afilado",
			detalle = string.format("Afilado %d Â· +4 daÃ±o por golpe", valor(player, "Afilado")),
			costoOro = costoA,
			materiales = mats,
			puede = valorStat(player, "Oro") >= costoA and puedeConMateriales(player, mats),
		})
	end
	return {npc = npcId, oro = valorStat(player, "Oro"), items = items}
end

local function enviarCatalogo(player: Player, npcId: string)
	CatalogoTienda:FireClient(player, catalogo(player, npcId))
end

--------------------------------------------------------------------------------
-- Compras
--------------------------------------------------------------------------------

local npcs: { [string]: Model } = {}
local carpetaNPCs = Workspace

local function npcCerca(player: Player, npcId: string): boolean
	local npc = npcs[npcId]
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not npc or not raiz or not raiz:IsA("BasePart") then
		return false
	end
	return (raiz.Position - npc:GetPivot().Position).Magnitude <= ALCANCE_NPC
end

local function comprar(player: Player, npcId: any, itemId: any)
	if type(npcId) ~= "string" or type(itemId) ~= "string" then
		return
	end
	if not npcs[npcId] then
		return
	end
	if not npcCerca(player, npcId) then
		Aviso:FireClient(player, "AcÃ©rcate al " .. npcId .. " para comprar")
		return
	end

	if npcId == "Mercader" then
		local costo: number
		if itemId == "Estamina" or itemId == "Defensa" then
			costo = if itemId == "Estamina" then precioEstamina(player) else precioDefensa(player)
			if valorStat(player, "Oro") < costo then
				Aviso:FireClient(player, "Oro insuficiente")
				return
			end
			sumarStat(player, "Oro", -costo)
			sumarPerfil(player, itemId, 1)
			Aviso:FireClient(player, string.format("%s mejorada (-%d Oro)", itemId, costo))
		elseif itemId == "Fuerza" then
			costo = precioFuerza(player)
			if valorStat(player, "Oro") < costo then
				Aviso:FireClient(player, "Oro insuficiente")
				return
			end
			sumarStat(player, "Oro", -costo)
			sumarStat(player, "Fuerza", 5)
			Aviso:FireClient(player, string.format("Fuerza +5 (-%d Oro)", costo))
		else
			return
		end
		enviarCatalogo(player, "Mercader")
	elseif npcId == "Cazador" then
		if itemId ~= "Afilado" then
			return
		end
		local costo = precioAfilado(player)
		local mats = materialesAfilado(player)
		if valorStat(player, "Oro") < costo then
			Aviso:FireClient(player, "Oro insuficiente")
			return
		end
		if not puedeConMateriales(player, mats) then
			Aviso:FireClient(player, "Faltan materiales")
			return
		end
		sumarStat(player, "Oro", -costo)
		for _, m in ipairs(mats) do
			sumarPerfil(player, m.nombre, -m.requerido)
		end
		sumarPerfil(player, "Afilado", 1)
		Aviso:FireClient(player, string.format("Arma afilada al nivel %d (-%d Oro)", valor(player, "Afilado"), costo))
		enviarCatalogo(player, "Cazador")
	end
end

--------------------------------------------------------------------------------
-- Pase de batalla
--------------------------------------------------------------------------------

local LEVELES_PASE = 10

local function estadoPase(player: Player)
	local nivel = valorStat(player, "Nivel")
	local reclamado = valor(player, "PaseReclamado")
	local tiers = {}
	for i = 1, LEVELES_PASE do
		local requisito = i * 2
		local estado = if i <= reclamado then "reclamado"
			elseif nivel >= requisito then "disponible"
			else "bloqueado"
		table.insert(tiers, {
			tier = i,
			requisito = requisito,
			oro = 120 * i,
			xp = 60 * i,
			estado = estado,
		})
	end
	return {nivel = nivel, reclamado = reclamado, tiers = tiers}
end

local function reclamarPase(player: Player)
	local nivel = valorStat(player, "Nivel")
	local reclamado = valor(player, "PaseReclamado")
	local siguiente = reclamado + 1
	if siguiente > LEVELES_PASE then
		Aviso:FireClient(player, "Pase completo")
		return
	end
	if nivel < siguiente * 2 then
		Aviso:FireClient(player, string.format("Necesitas nivel %d para el pase %d", siguiente * 2, siguiente))
		return
	end
	sumarPerfil(player, "PaseReclamado", 1)
	sumarStat(player, "Oro", 120 * siguiente)
	sumarStat(player, "XP", 60 * siguiente)
	Aviso:FireClient(player, string.format("Pase %d reclamado: +%d Oro, +%d XP", siguiente, 120 * siguiente, 60 * siguiente))
	EstadoPase:FireClient(player, estadoPase(player))
end

--------------------------------------------------------------------------------
-- Remotes
--------------------------------------------------------------------------------

Comprar.OnServerEvent:Connect(comprar)
PedirCatalogo.OnServerEvent:Connect(function(player: Player, npcId: any)
	if type(npcId) == "string" and npcs[npcId] then
		enviarCatalogo(player, npcId)
	end
end)
PedirPase.OnServerEvent:Connect(function(player: Player)
	EstadoPase:FireClient(player, estadoPase(player))
end)
ReclamarPase.OnServerEvent:Connect(reclamarPase)

--------------------------------------------------------------------------------
-- Nodos de materiales
--------------------------------------------------------------------------------

local function ocultarNodo(modelo: Model)
	modelo:SetAttribute("Disponible", false)
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Transparency = 1
			d.CanQuery = false
		elseif d:IsA("ProximityPrompt") or d:IsA("BillboardGui") or d:IsA("PointLight") then
			d.Enabled = false
		end
	end
end

local function mostrarNodo(modelo: Model, transparencias: { [BasePart]: number })
	modelo:SetAttribute("Disponible", true)
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Transparency = transparencias[d] or 0
			d.CanQuery = true
		elseif d:IsA("ProximityPrompt") or d:IsA("BillboardGui") or d:IsA("PointLight") then
			d.Enabled = true
		end
	end
end

local function conectarNodo(modelo: Model)
	local tipo = modelo:GetAttribute("Tipo")
	if tipo ~= "Savia" and tipo ~= "Cuarzo" and tipo ~= "Tela" then
		return
	end
	local transparencias: { [BasePart]: number } = {}
	for _, d in ipairs(modelo:GetDescendants()) do
		if d:IsA("BasePart") then
			transparencias[d] = d.Transparency
		elseif d:IsA("ProximityPrompt") then
			d.Triggered:Connect(function(player: Player)
				if not modelo:GetAttribute("Disponible") then
					return
				end
				local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				if not raiz or not raiz:IsA("BasePart") then
					return
				end
				if (raiz.Position - modelo:GetPivot().Position).Magnitude > 12 then
					return
				end
				ocultarNodo(modelo)
				sumarPerfil(player, tipo, 1)
				Aviso:FireClient(player, string.format("+1 %s", tipo))
				task.delay(ESPERA_NODO, function()
					if modelo.Parent then
						mostrarNodo(modelo, transparencias)
					end
				end)
			end)
		end
	end
	modelo:SetAttribute("Disponible", true)
end

local carpetaNodos = Workspace:WaitForChild("RecursosNodos", 15)
if carpetaNodos then
	for _, modelo in ipairs(carpetaNodos:GetChildren()) do
		if modelo:IsA("Model") then
			conectarNodo(modelo)
		end
	end
end

--------------------------------------------------------------------------------
-- NPCs: abrir tienda al hablar
--------------------------------------------------------------------------------

task.spawn(function()
	local mercader = Workspace:WaitForChild("NPC_Mercader", 20)
	local cazador = Workspace:WaitForChild("NPC_Cazador", 20)
	if mercader then
		npcs.Mercader = mercader
		local torso = mercader:WaitForChild("Torso", 10)
		local prompt = torso and torso:WaitForChild("HablarMercader", 10)
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.Triggered:Connect(function(player: Player)
				AbrirTienda:FireClient(player, "Mercader")
				task.delay(0.2, enviarCatalogo, player, "Mercader")
			end)
		end
	end
	if cazador then
		npcs.Cazador = cazador
		local torso = cazador:WaitForChild("Torso", 10)
		local prompt = torso and torso:WaitForChild("HablarCazador", 10)
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.Triggered:Connect(function(player: Player)
				AbrirTienda:FireClient(player, "Cazador")
				task.delay(0.2, enviarCatalogo, player, "Cazador")
			end)
		end
	end
end)

Players.PlayerRemoving:Connect(function() end)

```

---

## ARCHIVO: src/Server/Espada/ControlArma.client.lua

```luau
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local herramienta = script.Parent
local AtacarArma = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AtacarArma")

local equipada = false
local ultimo = 0

herramienta.Equipped:Connect(function()
	equipada = true
end)
herramienta.Unequipped:Connect(function()
	equipada = false
end)

UserInputService.InputBegan:Connect(function(entrada, procesado)
	if procesado or not equipada then
		return
	end
	if entrada.UserInputType == Enum.UserInputType.MouseButton2 then
		local ahora = os.clock()
		if ahora - ultimo < 0.12 then
			return
		end
		ultimo = ahora
		AtacarArma:FireServer()
	end
end)

```

---

## ARCHIVO: src/Gui/HUDMisionNivel/HUDMisionNivel.client.lua

```luau
--!strict
-- HUD: Nivel, XP, Oro, Fuerza y estado de la mision activa.
-- Las conexiones se crean una sola vez por sesion.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local ProgresoActualizado = Remotes:WaitForChild("ProgresoActualizado") :: RemoteEvent
local SubirNivel = Remotes:WaitForChild("SubirNivel") :: RemoteEvent

local FUENTE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FUENTE_SUAVE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)

local gui = playerGui:WaitForChild("HUDMisionNivel")

local function panel(nombre: string, posicion: UDim2, tamano: UDim2): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.AnchorPoint = Vector2.new(0, 0)
	f.Position = posicion
	f.Size = tamano
	f.BackgroundColor3 = Color3.fromRGB(22, 20, 26)
	f.BackgroundTransparency = 0.18
	f.BorderSizePixel = 0
	f.Parent = gui

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = f

	local s = Instance.new("UIStroke")
	s.Color = Color3.fromRGB(0, 0, 0)
	s.Thickness = 2
	s.Transparency = 0.15
	s.Parent = f

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.PaddingRight = UDim.new(0, 12)
	pad.PaddingTop = UDim.new(0, 9)
	pad.PaddingBottom = UDim.new(0, 9)
	pad.Parent = f

	return f
end

local function etiqueta(parent: Instance, texto: string, fuente: Font, color: Color3, tamano: UDim2, posicion: UDim2): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = texto
	l.FontFace = fuente
	l.TextColor3 = color
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextScaled = true
	l.Size = tamano
	l.Position = posicion
	l.Parent = parent
	return l
end

--------------------------------------------------------------------------------
-- Panel de estadisticas
--------------------------------------------------------------------------------

local stats = panel("Estadisticas", UDim2.fromOffset(18, 18), UDim2.fromOffset(232, 220))

local filaNivel = Instance.new("Frame")
filaNivel.BackgroundTransparency = 1
filaNivel.Size = UDim2.new(1, 0, 0, 26)
filaNivel.Parent = stats

local insignia = Instance.new("Frame")
insignia.Size = UDim2.fromOffset(26, 26)
insignia.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
insignia.BorderSizePixel = 0
insignia.Parent = filaNivel
local ci = Instance.new("UICorner"); ci.CornerRadius = UDim.new(0, 7); ci.Parent = insignia
local gi = Instance.new("UIGradient")
gi.Color = ColorSequence.new(Color3.fromRGB(255, 206, 92), Color3.fromRGB(226, 148, 40))
gi.Rotation = 90
gi.Parent = insignia
local si = Instance.new("UIStroke"); si.Color = Color3.new(0, 0, 0); si.Thickness = 2; si.Parent = insignia
local lblNivelNum = etiqueta(insignia, "1", FUENTE, Color3.fromRGB(48, 30, 8), UDim2.fromScale(1, 1), UDim2.fromScale(0, 0))
lblNivelNum.TextXAlignment = Enum.TextXAlignment.Center

local lblNivel = etiqueta(filaNivel, "NIVEL 1", FUENTE, Color3.fromRGB(255, 228, 168), UDim2.new(1, -34, 1, 0), UDim2.fromOffset(34, 0))

-- Barra de XP
local barraFondo = Instance.new("Frame")
barraFondo.Position = UDim2.fromOffset(0, 32)
barraFondo.Size = UDim2.new(1, 0, 0, 14)
barraFondo.BackgroundColor3 = Color3.fromRGB(48, 44, 56)
barraFondo.BorderSizePixel = 0
barraFondo.Parent = stats
local cb = Instance.new("UICorner"); cb.CornerRadius = UDim.new(0, 6); cb.Parent = barraFondo
local sb = Instance.new("UIStroke"); sb.Color = Color3.new(0, 0, 0); sb.Thickness = 2; sb.Transparency = 0.25; sb.Parent = barraFondo

local barraRelleno = Instance.new("Frame")
barraRelleno.Name = "Relleno"
barraRelleno.Size = UDim2.fromScale(0, 1)
barraRelleno.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
barraRelleno.BorderSizePixel = 0
barraRelleno.Parent = barraFondo
local cr = Instance.new("UICorner"); cr.CornerRadius = UDim.new(0, 6); cr.Parent = barraRelleno
local gr = Instance.new("UIGradient")
gr.Color = ColorSequence.new(Color3.fromRGB(120, 226, 255), Color3.fromRGB(72, 128, 255))
gr.Rotation = 90
gr.Parent = barraRelleno

local lblXP = etiqueta(stats, "XP 0 / 100", FUENTE_SUAVE, Color3.fromRGB(214, 226, 255), UDim2.new(1, 0, 0, 16), UDim2.fromOffset(0, 50))
lblXP.TextXAlignment = Enum.TextXAlignment.Right

-- Oro y Fuerza
local lblOro = etiqueta(stats, "ORO  100", FUENTE, Color3.fromRGB(255, 214, 96), UDim2.new(0.46, 0, 0, 22), UDim2.fromOffset(0, 72))
local lblFuerza = etiqueta(stats, "FUERZA  10", FUENTE, Color3.fromRGB(255, 160, 128), UDim2.new(0.52, 0, 0, 22), UDim2.fromOffset(100, 72))
lblFuerza.TextXAlignment = Enum.TextXAlignment.Right

local lblDefensa = etiqueta(stats, "DEFENSA  1", FUENTE_SUAVE, Color3.fromRGB(186, 226, 255), UDim2.new(0.46, 0, 0, 20), UDim2.fromOffset(0, 98))
local lblAfilado = etiqueta(stats, "AFILADO  1", FUENTE_SUAVE, Color3.fromRGB(226, 214, 255), UDim2.new(0.52, 0, 0, 20), UDim2.fromOffset(100, 98))
lblAfilado.TextXAlignment = Enum.TextXAlignment.Right

local lblMateriales = etiqueta(stats, "SAVIA 0 Â· CUARZO 0 Â· TELA 0", FUENTE_SUAVE, Color3.fromRGB(198, 226, 198), UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 124))

-- Barra de estamina
local barraEstamina = Instance.new("Frame")
barraEstamina.Position = UDim2.fromOffset(0, 148)
barraEstamina.Size = UDim2.new(1, 0, 0, 10)
barraEstamina.BackgroundColor3 = Color3.fromRGB(44, 52, 48)
barraEstamina.BorderSizePixel = 0
barraEstamina.Parent = stats
local ce = Instance.new("UICorner"); ce.CornerRadius = UDim.new(0, 5); ce.Parent = barraEstamina
local se = Instance.new("UIStroke"); se.Color = Color3.new(0, 0, 0); se.Thickness = 2; se.Transparency = 0.3; se.Parent = barraEstamina

local barraEstaminaRelleno = Instance.new("Frame")
barraEstaminaRelleno.Name = "RellenoEstamina"
barraEstaminaRelleno.Size = UDim2.fromScale(1, 1)
barraEstaminaRelleno.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
barraEstaminaRelleno.BorderSizePixel = 0
barraEstaminaRelleno.Parent = barraEstamina
local cer = Instance.new("UICorner"); cer.CornerRadius = UDim.new(0, 5); cer.Parent = barraEstaminaRelleno
local ger = Instance.new("UIGradient")
ger.Color = ColorSequence.new(Color3.fromRGB(160, 255, 190), Color3.fromRGB(64, 200, 132))
ger.Rotation = 90
ger.Parent = barraEstaminaRelleno

local lblEstamina = etiqueta(stats, "ESTAMINA  110 / 110", FUENTE_SUAVE, Color3.fromRGB(198, 232, 210), UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 162))

local lblMisionTitulo = etiqueta(stats, "SIN MISIÃ“N", FUENTE_SUAVE, Color3.fromRGB(176, 172, 186), UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 188))

--------------------------------------------------------------------------------
-- Panel de mision
--------------------------------------------------------------------------------

local mision = panel("Mision", UDim2.new(0.5, 0, 0, 18), UDim2.fromOffset(300, 74))
mision.AnchorPoint = Vector2.new(0.5, 0)

local lblMisionNombre = etiqueta(mision, "Sin misiÃ³n", FUENTE, Color3.fromRGB(236, 232, 222), UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 0))
lblMisionNombre.TextXAlignment = Enum.TextXAlignment.Center

local lblMisionProgreso = etiqueta(mision, "", FUENTE, Color3.fromRGB(255, 214, 120), UDim2.new(1, 0, 0, 24), UDim2.fromOffset(0, 26))
lblMisionProgreso.TextXAlignment = Enum.TextXAlignment.Center

local aviso = Instance.new("TextLabel")
aviso.Name = "Aviso"
aviso.BackgroundTransparency = 1
aviso.FontFace = FUENTE_SUAVE
aviso.Text = ""
aviso.TextColor3 = Color3.fromRGB(232, 240, 255)
aviso.TextStrokeTransparency = 0
aviso.TextStrokeColor3 = Color3.new(0, 0, 0)
aviso.TextScaled = true
aviso.AnchorPoint = Vector2.new(0.5, 0)
aviso.Position = UDim2.new(0.5, 0, 0, 100)
aviso.Size = UDim2.fromOffset(420, 24)
aviso.TextTransparency = 1
aviso.Parent = gui

local bannerNivel = Instance.new("TextLabel")
bannerNivel.Name = "SubidaDeNivel"
bannerNivel.BackgroundTransparency = 1
bannerNivel.FontFace = FUENTE
bannerNivel.Text = ""
bannerNivel.TextColor3 = Color3.fromRGB(255, 214, 96)
bannerNivel.TextStrokeTransparency = 0
bannerNivel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
bannerNivel.TextScaled = true
bannerNivel.AnchorPoint = Vector2.new(0.5, 0.5)
bannerNivel.Position = UDim2.new(0.5, 0, 0.38, 0)
bannerNivel.Size = UDim2.fromOffset(420, 54)
bannerNivel.TextTransparency = 1
bannerNivel.Parent = gui

--------------------------------------------------------------------------------
-- Disposicion: en pantallas estrechas (movil) la mision y los avisos bajan para
-- no montarse encima del panel de estadisticas.
--------------------------------------------------------------------------------

local function ajustarDisposicion()
	local ancho = gui.AbsoluteSize.X
	if ancho > 0 and ancho < 820 then
		mision.Position = UDim2.new(0.5, 0, 0, 246)
		mision.Size = UDim2.new(1, -36, 0, 66)
		aviso.Position = UDim2.new(0.5, 0, 0, 320)
		aviso.Size = UDim2.new(1, -36, 0, 24)
		bannerNivel.Position = UDim2.new(0.5, 0, 0.55, 0)
	else
		mision.Position = UDim2.new(0.5, 0, 0, 18)
		mision.Size = UDim2.fromOffset(300, 74)
		aviso.Position = UDim2.new(0.5, 0, 0, 100)
		aviso.Size = UDim2.fromOffset(420, 24)
		bannerNivel.Position = UDim2.new(0.5, 0, 0.38, 0)
	end
end

ajustarDisposicion()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(ajustarDisposicion)

--------------------------------------------------------------------------------
-- Datos
--------------------------------------------------------------------------------

local leaderstats = player:WaitForChild("leaderstats")
local vNivel = leaderstats:WaitForChild("Nivel") :: IntValue
local vOro = leaderstats:WaitForChild("Oro") :: IntValue
local vFuerza = leaderstats:WaitForChild("Fuerza") :: IntValue
local vXP = leaderstats:WaitForChild("XP") :: IntValue

local perfil = player:WaitForChild("Perfil") :: Folder
local vDefensa = perfil:WaitForChild("Defensa") :: IntValue
local vAfilado = perfil:WaitForChild("Afilado") :: IntValue
local vSavia = perfil:WaitForChild("Savia") :: IntValue
local vCuarzo = perfil:WaitForChild("Cuarzo") :: IntValue
local vTela = perfil:WaitForChild("Tela") :: IntValue

local function refrescar()
	local nivel = vNivel.Value
	lblNivel.Text = "NIVEL " .. nivel
	lblNivelNum.Text = tostring(nivel)
	lblOro.Text = "ORO  " .. vOro.Value
	lblFuerza.Text = "FUERZA  " .. vFuerza.Value
	lblDefensa.Text = "DEFENSA  " .. vDefensa.Value
	lblAfilado.Text = "AFILADO  " .. vAfilado.Value
	lblMateriales.Text = string.format("SAVIA %d Â· CUARZO %d Â· TELA %d", vSavia.Value, vCuarzo.Value, vTela.Value)

	local meta = nivel * 100
	lblXP.Text = string.format("XP %d / %d", vXP.Value, meta)
	local fraccion = math.clamp(vXP.Value / meta, 0, 1)
	TweenService:Create(barraRelleno, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(fraccion, 1) }):Play()
end

local function mostrarAviso(texto: string)
	if texto == "" then
		return
	end
	aviso.Text = texto
	aviso.TextTransparency = 0
	task.delay(2.6, function()
		if aviso.Text == texto then
			TweenService:Create(aviso, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		end
	end)
end

refrescar()
vNivel.Changed:Connect(refrescar)
vOro.Changed:Connect(refrescar)
vFuerza.Changed:Connect(refrescar)
vXP.Changed:Connect(refrescar)
vDefensa.Changed:Connect(refrescar)
vAfilado.Changed:Connect(refrescar)
vSavia.Changed:Connect(refrescar)
vCuarzo.Changed:Connect(refrescar)
vTela.Changed:Connect(refrescar)

local function refrescarEstamina()
	local maximo = player:GetAttribute("EstaminaMaxima") or 100
	local actual = player:GetAttribute("EstaminaActual") or maximo
	lblEstamina.Text = string.format("ESTAMINA  %d / %d", actual, maximo)
	local fraccion = if maximo > 0 then math.clamp(actual / maximo, 0, 1) else 1
	TweenService:Create(barraEstaminaRelleno, TweenInfo.new(0.2), { Size = UDim2.fromScale(fraccion, 1) }):Play()
end
refrescarEstamina()
player:GetAttributeChangedSignal("EstaminaActual"):Connect(refrescarEstamina)
player:GetAttributeChangedSignal("EstaminaMaxima"):Connect(refrescarEstamina)

ProgresoActualizado.OnClientEvent:Connect(function(datos)
	local misionId = datos.mision
	if misionId then
		lblMisionNombre.Text = datos.titulo
		lblMisionProgreso.Text = string.format("MisiÃ³n: %d/%d", datos.progreso, datos.meta)
		lblMisionTitulo.Text = "MISIÃ“N ACTIVA"
		lblMisionTitulo.TextColor3 = Color3.fromRGB(255, 214, 120)
	else
		lblMisionNombre.Text = "Sin misiÃ³n"
		lblMisionProgreso.Text = ""
		lblMisionTitulo.Text = "SIN MISIÃ“N"
		lblMisionTitulo.TextColor3 = Color3.fromRGB(176, 172, 186)
	end
	if datos.mensaje and datos.mensaje ~= "" then
		mostrarAviso(datos.mensaje)
	end
end)

local Aviso = Remotes:WaitForChild("Aviso") :: RemoteEvent
Aviso.OnClientEvent:Connect(mostrarAviso)

SubirNivel.OnClientEvent:Connect(function(nivel: number)
	bannerNivel.Text = "Â¡NIVEL " .. nivel .. "!"
	bannerNivel.TextTransparency = 0
	bannerNivel.Size = UDim2.fromOffset(300, 40)
	TweenService:Create(bannerNivel, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(420, 54),
	}):Play()
	task.delay(2.2, function()
		TweenService:Create(bannerNivel, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
	end)
end)

```

---

## ARCHIVO: src/Gui/MenuJuego/MenuJuego.client.lua

```luau
--!strict
-- Menu principal, tienda (Mercader/Cazador), pase de batalla y opciones.
-- Todo se construye una sola vez por sesion: sin conexiones duplicadas.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = script.Parent :: ScreenGui

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local AbrirTienda = Remotes:WaitForChild("AbrirTienda") :: RemoteEvent
local CatalogoTienda = Remotes:WaitForChild("CatalogoTienda") :: RemoteEvent
local Comprar = Remotes:WaitForChild("Comprar") :: RemoteEvent
local PedirCatalogo = Remotes:WaitForChild("PedirCatalogo") :: RemoteEvent
local PedirPase = Remotes:WaitForChild("PedirPase") :: RemoteEvent
local ReclamarPase = Remotes:WaitForChild("ReclamarPase") :: RemoteEvent
local EstadoPase = Remotes:WaitForChild("EstadoPase") :: RemoteEvent

local FUENTE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FUENTE_SUAVE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)

local FONDO = Color3.fromRGB(22, 20, 26)
local DORADO = Color3.fromRGB(255, 206, 92)
local TEXTO = Color3.fromRGB(236, 232, 222)
local GRIS = Color3.fromRGB(150, 146, 160)

local function redondear(inst: Instance, radio: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radio)
	c.Parent = inst
end

local function borde(inst: Instance, grosor: number, color: Color3?, transparencia: number?)
	local s = Instance.new("UIStroke")
	s.Thickness = grosor
	s.Color = color or Color3.new(0, 0, 0)
	s.Transparency = transparencia or 0.15
	s.Parent = inst
end

local function panelPadre(nombre: string, padre: Instance): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.BackgroundColor3 = FONDO
	f.BackgroundTransparency = 0.08
	f.BorderSizePixel = 0
	f.Parent = padre
	redondear(f, 12)
	borde(f, 2)
	return f
end

local function texto(padre: Instance, contenido: string, posicion: UDim2, tamano: UDim2, color: Color3, fuente: Font, alineado: Enum.TextXAlignment?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = contenido
	l.FontFace = fuente
	l.TextColor3 = color
	l.TextScaled = true
	l.TextXAlignment = alineado or Enum.TextXAlignment.Left
	l.Position = posicion
	l.Size = tamano
	l.Parent = padre
	return l
end

local function boton(padre: Instance, contenido: string, posicion: UDim2, tamano: UDim2, color: Color3, accion: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = color
	b.BorderSizePixel = 0
	b.Text = contenido
	b.FontFace = FUENTE
	b.TextColor3 = Color3.fromRGB(28, 22, 12)
	b.TextScaled = true
	b.AutoButtonColor = true
	b.Position = posicion
	b.Size = tamano
	b.Parent = padre
	redondear(b, 8)
	borde(b, 2)
	b.Activated:Connect(accion)
	return b
end

--------------------------------------------------------------------------------
-- Boton MENU
--------------------------------------------------------------------------------

local botonMenu = Instance.new("TextButton")
botonMenu.Name = "BotonMenu"
botonMenu.AnchorPoint = Vector2.new(1, 0)
botonMenu.Position = UDim2.new(1, -18, 0, 18)
botonMenu.Size = UDim2.fromOffset(104, 36)
botonMenu.BackgroundColor3 = FONDO
botonMenu.BackgroundTransparency = 0.08
botonMenu.Text = "MENÃš"
botonMenu.FontFace = FUENTE
botonMenu.TextColor3 = DORADO
botonMenu.TextScaled = true
botonMenu.BorderSizePixel = 0
botonMenu.ZIndex = 20
botonMenu.Parent = gui
redondear(botonMenu, 10)
borde(botonMenu, 2)

--------------------------------------------------------------------------------
-- Ventana
--------------------------------------------------------------------------------

local ventana = panelPadre("Ventana", gui)
ventana.AnchorPoint = Vector2.new(0.5, 0.5)
ventana.Position = UDim2.fromScale(0.5, 0.5)
ventana.Size = UDim2.new(1, -40, 1, -120)
ventana.ZIndex = 30
ventana.Visible = false
local limite = Instance.new("UISizeConstraint")
limite.MaxSize = Vector2.new(520, 420)
limite.Parent = ventana

local titulo = texto(ventana, "MENÃš", UDim2.fromOffset(18, 10), UDim2.new(1, -110, 0, 30), DORADO, FUENTE)

local botonCerrar = boton(ventana, "X", UDim2.new(1, -46, 0, 12), UDim2.fromOffset(34, 30), Color3.fromRGB(214, 96, 84), function() end)
botonCerrar.TextColor3 = Color3.fromRGB(255, 240, 235)

local contenido = Instance.new("Frame")
contenido.Name = "Contenido"
contenido.BackgroundTransparency = 1
contenido.Position = UDim2.fromOffset(16, 50)
contenido.Size = UDim2.new(1, -32, 1, -66)
contenido.Parent = ventana

local function seccion(nombre: string): Frame
	local f = Instance.new("Frame")
	f.Name = nombre
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromScale(1, 1)
	f.Visible = false
	f.Parent = contenido
	return f
end

local secTienda = seccion("Tienda")
local secPase = seccion("Pase")
local secOpciones = seccion("Opciones")
local secMenu = seccion("Principal")

--------------------------------------------------------------------------------
-- Seccion principal
--------------------------------------------------------------------------------

local filaBotones = Instance.new("Frame")
filaBotones.BackgroundTransparency = 1
filaBotones.Size = UDim2.new(1, 0, 0, 56)
filaBotones.Position = UDim2.fromOffset(0, 6)
filaBotones.Parent = secMenu

local botonTienda = boton(filaBotones, "TIENDA", UDim2.fromOffset(0, 0), UDim2.new(0.32, -6, 1, 0), DORADO, function() end)
local botonPase = boton(filaBotones, "PASE", UDim2.new(0.34, 0, 0, 0), UDim2.new(0.32, -6, 1, 0), Color3.fromRGB(150, 200, 255), function() end)
local botonOpciones = boton(filaBotones, "OPCIONES", UDim2.new(0.68, 0, 0, 0), UDim2.new(0.32, 0, 1, 0), Color3.fromRGB(198, 184, 240), function() end)

local ayudaMenu = texto(secMenu, "Habla con el Mercader o con el Cazador para comerciar.\nClic derecho = atacar. E = interactuar.", UDim2.fromOffset(4, 80), UDim2.new(1, -8, 0, 60), GRIS, FUENTE_SUAVE)
ayudaMenu.TextWrapped = true
ayudaMenu.TextYAlignment = Enum.TextYAlignment.Top

local resumen = texto(secMenu, "", UDim2.fromOffset(4, 150), UDim2.new(1, -8, 0, 90), TEXTO, FUENTE_SUAVE)
resumen.TextWrapped = true
resumen.TextYAlignment = Enum.TextYAlignment.Top

local function refrescarResumen()
	local est = player:FindFirstChild("leaderstats")
	local perfil = player:FindFirstChild("Perfil")
	if not est or not perfil then
		return
	end
	resumen.Text = string.format(
		"Nivel %d Â· Oro %d Â· Fuerza %d\nEstamina %d Â· Defensa %d Â· Afilado %d\nSavia %d Â· Cuarzo %d Â· Tela %d\nMisiÃ³n Mercader: %d Â· MisiÃ³n Cazador: %d",
		est.Nivel.Value, est.Oro.Value, est.Fuerza.Value,
		perfil.Estamina.Value, perfil.Defensa.Value, perfil.Afilado.Value,
		perfil.Savia.Value, perfil.Cuarzo.Value, perfil.Tela.Value,
		perfil.MisionMercader.Value, perfil.MisionCazador.Value
	)
end

--------------------------------------------------------------------------------
-- Seccion tienda
--------------------------------------------------------------------------------

local cabeceraTienda = Instance.new("Frame")
cabeceraTienda.BackgroundTransparency = 1
cabeceraTienda.Size = UDim2.new(1, 0, 0, 40)
cabeceraTienda.Parent = secTienda

local botonTabMercader = boton(cabeceraTienda, "MERCADER", UDim2.fromOffset(0, 0), UDim2.new(0.32, 0, 1, 0), DORADO, function() end)
local botonTabCazador = boton(cabeceraTienda, "CAZADOR", UDim2.new(0.34, 0, 0, 0), UDim2.new(0.32, 0, 1, 0), Color3.fromRGB(198, 184, 240), function() end)
local lblOroTienda = texto(cabeceraTienda, "ORO 0", UDim2.new(0.68, 0, 0, 0), UDim2.new(0.32, 0, 1, 0), DORADO, FUENTE, Enum.TextXAlignment.Right)

local listaTienda = Instance.new("ScrollingFrame")
listaTienda.Name = "Lista"
listaTienda.BackgroundTransparency = 1
listaTienda.BorderSizePixel = 0
listaTienda.Position = UDim2.fromOffset(0, 48)
listaTienda.Size = UDim2.new(1, 0, 1, -48)
listaTienda.CanvasSize = UDim2.new()
listaTienda.AutomaticCanvasSize = Enum.AutomaticSize.Y
listaTienda.ScrollBarThickness = 6
listaTienda.ScrollBarImageColor3 = DORADO
listaTienda.Parent = secTienda

local tiendaActual = "Mercader"
local TAB_APAGADA = Color3.fromRGB(74, 70, 86)
local TAB_TEXTO_APAGADO = Color3.fromRGB(230, 226, 236)

local function marcarTab()
	local mercader = tiendaActual == "Mercader"
	botonTabMercader.BackgroundColor3 = if mercader then DORADO else TAB_APAGADA
	botonTabCazador.BackgroundColor3 = if mercader then TAB_APAGADA else Color3.fromRGB(198, 184, 240)
	botonTabMercader.TextColor3 = if mercader then Color3.fromRGB(28, 22, 12) else TAB_TEXTO_APAGADO
	botonTabCazador.TextColor3 = if mercader then TAB_TEXTO_APAGADO else Color3.fromRGB(28, 22, 12)
end

local function limpiar(inst: Instance)
	for _, c in ipairs(inst:GetChildren()) do
		if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then
			c:Destroy()
		end
	end
end

local function renderCatalogo(datos)
	if type(datos) ~= "table" then
		return
	end
	tiendaActual = datos.npc or tiendaActual
	marcarTab()
	lblOroTienda.Text = "ORO " .. tostring(datos.oro or 0)
	limpiar(listaTienda)
	local alto = 0
	for _, item in ipairs(datos.items or {}) do
		local tarjeta = Instance.new("Frame")
		tarjeta.BackgroundColor3 = Color3.fromRGB(34, 31, 40)
		tarjeta.BorderSizePixel = 0
		tarjeta.Position = UDim2.fromOffset(0, alto)
		tarjeta.Size = UDim2.new(1, -8, 0, 76)
		tarjeta.Parent = listaTienda
		redondear(tarjeta, 10)
		borde(tarjeta, 2, Color3.fromRGB(70, 66, 82), 0.4)

		texto(tarjeta, item.nombre, UDim2.fromOffset(14, 8), UDim2.new(0.5, 0, 0, 24), TEXTO, FUENTE)
		texto(tarjeta, item.detalle, UDim2.fromOffset(14, 34), UDim2.new(0.62, 0, 0, 20), GRIS, FUENTE_SUAVE)

		local partes = {string.format("%d Oro", item.costoOro)}
		for _, m in ipairs(item.materiales or {}) do
			table.insert(partes, string.format("%s %d/%d", m.nombre, m.tiene, m.requerido))
		end
		local colorCoste = if item.puede then DORADO else Color3.fromRGB(214, 120, 110)
		texto(tarjeta, table.concat(partes, " Â· "), UDim2.fromOffset(14, 52), UDim2.new(0.62, 0, 0, 18), colorCoste, FUENTE_SUAVE)

		local comprar = boton(tarjeta, if item.puede then "COMPRAR" else "FALTA", UDim2.new(1, -128, 0.5, -17), UDim2.fromOffset(112, 34), if item.puede then DORADO else Color3.fromRGB(96, 92, 104), function() end)
		if not item.puede then
			comprar.TextColor3 = Color3.fromRGB(230, 226, 236)
			comprar.Active = false
		else
			comprar.Activated:Connect(function()
				Comprar:FireServer(tiendaActual, item.id)
			end)
		end
		alto += 84
	end
	listaTienda.CanvasSize = UDim2.fromOffset(0, alto)
end

--------------------------------------------------------------------------------
-- Seccion pase
--------------------------------------------------------------------------------

local listaPase = Instance.new("ScrollingFrame")
listaPase.Name = "ListaPase"
listaPase.BackgroundTransparency = 1
listaPase.BorderSizePixel = 0
listaPase.Size = UDim2.fromScale(1, 1)
listaPase.CanvasSize = UDim2.new()
listaPase.AutomaticCanvasSize = Enum.AutomaticSize.Y
listaPase.ScrollBarThickness = 6
listaPase.ScrollBarImageColor3 = DORADO
listaPase.Parent = secPase

local function renderPase(datos)
	if type(datos) ~= "table" or type(datos.tiers) ~= "table" then
		return
	end
	limpiar(listaPase)
	local alto = 0
	local cabecera = texto(listaPase, string.format("NIVEL %d Â· pase %d/10", datos.nivel or 1, datos.reclamado or 0), UDim2.fromOffset(0, 0), UDim2.new(1, -8, 0, 26), DORADO, FUENTE)
	cabecera.Name = "CabeceraPase"
	alto = 34
	for _, tier in ipairs(datos.tiers) do
		local fila = Instance.new("Frame")
		fila.BackgroundColor3 = Color3.fromRGB(34, 31, 40)
		fila.BorderSizePixel = 0
		fila.Position = UDim2.fromOffset(0, alto)
		fila.Size = UDim2.new(1, -8, 0, 56)
		fila.Parent = listaPase
		redondear(fila, 10)
		borde(fila, 2, Color3.fromRGB(70, 66, 82), 0.4)

		texto(fila, string.format("Pase %d", tier.tier), UDim2.fromOffset(14, 6), UDim2.new(0.4, 0, 0, 22), TEXTO, FUENTE)
		texto(fila, string.format("Nivel %d Â· +%d Oro Â· +%d XP", tier.requisito, tier.oro, tier.xp), UDim2.fromOffset(14, 30), UDim2.new(0.66, 0, 0, 18), GRIS, FUENTE_SUAVE)

		local colorEstado = if tier.estado == "disponible" then DORADO elseif tier.estado == "reclamado" then Color3.fromRGB(120, 200, 140) else Color3.fromRGB(96, 92, 104)
		local etiquetaEstado = texto(fila, if tier.estado == "disponible" then "RECLAMAR" elseif tier.estado == "reclamado" then "RECLAMADO" else "BLOQUEADO", UDim2.new(1, -134, 0, 0), UDim2.fromOffset(120, 56), colorEstado, FUENTE, Enum.TextXAlignment.Right)
		etiquetaEstado.Name = "Estado"

		if tier.estado == "disponible" then
			local b = Instance.new("TextButton")
			b.BackgroundTransparency = 1
			b.Text = ""
			b.Size = UDim2.new(1, 0, 1, 0)
			b.Parent = fila
			b.Activated:Connect(function()
				ReclamarPase:FireServer()
			end)
		end
		alto += 64
	end
	listaPase.CanvasSize = UDim2.fromOffset(0, alto + 8)
end

--------------------------------------------------------------------------------
-- Seccion opciones
--------------------------------------------------------------------------------

local mostrarHUD = true

local function filaOpcion(nombre: string, textoBoton: string, alPulsar: () -> ()): TextButton
	local f = Instance.new("Frame")
	f.BackgroundColor3 = Color3.fromRGB(34, 31, 40)
	f.BorderSizePixel = 0
	f.Size = UDim2.new(1, -8, 0, 48)
	f.Parent = secOpciones
	redondear(f, 10)
	borde(f, 2, Color3.fromRGB(70, 66, 82), 0.4)
	texto(f, nombre, UDim2.fromOffset(14, 0), UDim2.new(0.6, 0, 1, 0), TEXTO, FUENTE_SUAVE)
	local b = boton(f, textoBoton, UDim2.new(1, -124, 0.5, -15), UDim2.fromOffset(108, 30), DORADO, alPulsar)
	return b
end

local layoutOpciones = Instance.new("UIListLayout")
layoutOpciones.Padding = UDim.new(0, 8)
layoutOpciones.Parent = secOpciones

-- Los botones se declaran antes de asignarlos: dentro del callback el local
-- debe existir ya, si no la referencia apunta a un global nil.
local botonHUD: TextButton
local botonSombras: TextButton
local botonLuces: TextButton

botonHUD = filaOpcion("Mostrar HUD", "SÃ", function()
	mostrarHUD = not mostrarHUD
	botonHUD.Text = if mostrarHUD then "SÃ" else "NO"
	local hud = playerGui:FindFirstChild("HUDMisionNivel")
	if hud and hud:IsA("ScreenGui") then
		hud.Enabled = mostrarHUD
	end
end)

botonSombras = filaOpcion("Sombras", "SÃ", function()
	Lighting.GlobalShadows = not Lighting.GlobalShadows
	botonSombras.Text = if Lighting.GlobalShadows then "SÃ" else "NO"
end)

botonLuces = filaOpcion("Luces de antorchas", "SÃ", function()
	local activas = botonLuces:GetAttribute("Activas")
	local nuevas = activas ~= true
	botonLuces:SetAttribute("Activas", nuevas)
	botonLuces.Text = if nuevas then "SÃ" else "NO"
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("PointLight") then
			d.Enabled = nuevas
		end
	end
end)
-- Las luces empiezan encendidas: el primer clic debe apagarlas.
botonLuces:SetAttribute("Activas", true)

--------------------------------------------------------------------------------
-- Navegacion
--------------------------------------------------------------------------------

-- Boton de atras en la barra de titulo (solo en las secciones)
local botonAtras = boton(ventana, "ATRÃS", UDim2.new(1, -136, 0, 12), UDim2.fromOffset(80, 30), Color3.fromRGB(198, 184, 240), function() end)

local function mostrar(nombreSeccion: string)
	titulo.Text = if nombreSeccion == "Tienda" then "TIENDA"
		elseif nombreSeccion == "Pase" then "PASE DE BATALLA"
		elseif nombreSeccion == "Opciones" then "OPCIONES"
		else "MENÃš"
	secMenu.Visible = nombreSeccion == "Principal"
	secTienda.Visible = nombreSeccion == "Tienda"
	secPase.Visible = nombreSeccion == "Pase"
	secOpciones.Visible = nombreSeccion == "Opciones"
	botonAtras.Visible = nombreSeccion ~= "Principal"
	if nombreSeccion == "Principal" then
		refrescarResumen()
	end
	if nombreSeccion == "Pase" then
		PedirPase:FireServer()
	end
	if nombreSeccion == "Tienda" then
		marcarTab()
		PedirCatalogo:FireServer(tiendaActual)
	end
	ventana.Visible = true
end

local function cerrar()
	ventana.Visible = false
end

-- La seccion de tienda vuelve al menu con el boton ATRÃS de la barra de titulo.
botonAtras.Activated:Connect(function() mostrar("Principal") end)

botonCerrar.Activated:Connect(cerrar)
botonMenu.Activated:Connect(function()
	if ventana.Visible then
		cerrar()
	else
		mostrar("Principal")
	end
end)

botonTienda.Activated:Connect(function() mostrar("Tienda") end)
botonPase.Activated:Connect(function() mostrar("Pase") end)
botonOpciones.Activated:Connect(function() mostrar("Opciones") end)
botonTabMercader.Activated:Connect(function()
	tiendaActual = "Mercader"
	marcarTab()
	PedirCatalogo:FireServer("Mercader")
end)
botonTabCazador.Activated:Connect(function()
	tiendaActual = "Cazador"
	marcarTab()
	PedirCatalogo:FireServer("Cazador")
end)

-- La seccion de tienda vuelve al menu con el boton ATRÃS de la barra de titulo.

--------------------------------------------------------------------------------
-- Remotes
--------------------------------------------------------------------------------

AbrirTienda.OnClientEvent:Connect(function(npcId: string)
	tiendaActual = if npcId == "Cazador" then "Cazador" else "Mercader"
	mostrar("Tienda")
end)

-- Solo se redibuja la lista: volver a llamar a mostrar() reenviaria PedirCatalogo
-- y crearia un bucle de render que destruye los botones bajo el cursor.
CatalogoTienda.OnClientEvent:Connect(renderCatalogo)

EstadoPase.OnClientEvent:Connect(renderPase)

--------------------------------------------------------------------------------
-- Atajos y cierre
--------------------------------------------------------------------------------

UserInputService.InputBegan:Connect(function(entrada, procesado)
	if procesado then
		return
	end
	if entrada.KeyCode == Enum.KeyCode.Escape and ventana.Visible then
		cerrar()
	elseif entrada.KeyCode == Enum.KeyCode.M then
		if ventana.Visible then cerrar() else mostrar("Principal") end
	end
end)

local est = player:WaitForChild("leaderstats")
local perfil = player:WaitForChild("Perfil")
for _, v in ipairs({est.Nivel, est.Oro, est.Fuerza, perfil.Estamina, perfil.Defensa, perfil.Afilado, perfil.Savia, perfil.Cuarzo, perfil.Tela, perfil.MisionMercader, perfil.MisionCazador}) do
	if v:IsA("IntValue") then
		v.Changed:Connect(function()
			if secMenu.Visible and ventana.Visible then
				refrescarResumen()
			end
		end)
	end
end

```

---

## ARCHIVO: src/Gui/PanelRebirth/PanelRebirth.client.lua

```luau
--!strict
-- Panel de Rebirth (cliente).
--
-- El ScreenGui tiene ResetOnSpawn = false, asi que este LocalScript se ejecuta
-- una sola vez por sesion: al reaparecer no se reconstruye la interfaz ni se
-- acumulan conexiones a los RemoteEvents.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SolicitarRebirth = Remotes:WaitForChild("SolicitarRebirth") :: RemoteEvent
local PedirEstadoRebirth = Remotes:WaitForChild("PedirEstadoRebirth") :: RemoteEvent
local EstadoRebirth = Remotes:WaitForChild("EstadoRebirth") :: RemoteEvent
local RebirthCompletado = Remotes:WaitForChild("RebirthCompletado") :: RemoteEvent

local gui = script.Parent :: ScreenGui

-- Extra: si por alguna razon el ScreenGui se clona dos veces, solo se construye
-- una interfaz.
if gui:GetAttribute("Construido") then
	return
end
gui:SetAttribute("Construido", true)

local FUENTE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)
local FUENTE_SUAVE = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)

local FONDO = Color3.fromRGB(22, 20, 26)
local DORADO = Color3.fromRGB(255, 206, 92)
local TEXTO = Color3.fromRGB(236, 232, 222)
local GRIS = Color3.fromRGB(160, 156, 170)
local VERDE = Color3.fromRGB(150, 230, 150)
local ROJO = Color3.fromRGB(255, 160, 140)

--------------------------------------------------------------------------------
-- Utilidades
--------------------------------------------------------------------------------

local function redondear(inst: Instance, radio: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radio)
	c.Parent = inst
end

local function borde(inst: Instance, grosor: number, color: Color3?, transparencia: number?)
	local s = Instance.new("UIStroke")
	s.Thickness = grosor
	s.Color = color or Color3.new(0, 0, 0)
	s.Transparency = transparencia or 0.15
	s.Parent = inst
end

local function texto(padre: Instance, contenido: string, posicion: UDim2, tamano: UDim2, color: Color3, fuente: Font): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = contenido
	l.FontFace = fuente
	l.TextColor3 = color
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Position = posicion
	l.Size = tamano
	l.Parent = padre
	return l
end

local function miles(n: number): string
	local s = tostring(math.max(0, math.floor(n)))
	local conComas = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (string.gsub(conComas, "^,", ""))
end

--------------------------------------------------------------------------------
-- Estado local
--------------------------------------------------------------------------------

local datos = {
	rebirths = 0,
	coste = 1000,
	multiplicador = 1,
	oro = 0,
}

local confirmando = false
local tieneEstado = false

--------------------------------------------------------------------------------
-- Boton para abrir el panel
--------------------------------------------------------------------------------

local botonAbrir = Instance.new("TextButton")
botonAbrir.Name = "BotonRebirth"
botonAbrir.AnchorPoint = Vector2.new(1, 0)
botonAbrir.Position = UDim2.new(1, -18, 0, 62)
botonAbrir.Size = UDim2.fromOffset(104, 36)
botonAbrir.BackgroundColor3 = Color3.fromRGB(58, 44, 84)
botonAbrir.BackgroundTransparency = 0.05
botonAbrir.BorderSizePixel = 0
botonAbrir.Text = "REBIRTH 0"
botonAbrir.FontFace = FUENTE
botonAbrir.TextColor3 = DORADO
botonAbrir.TextScaled = true
botonAbrir.ZIndex = 25
botonAbrir.Parent = gui
redondear(botonAbrir, 10)
borde(botonAbrir, 2, Color3.fromRGB(150, 120, 220), 0.2)

--------------------------------------------------------------------------------
-- Panel
--------------------------------------------------------------------------------

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(300, 292)
panel.BackgroundColor3 = FONDO
panel.BackgroundTransparency = 0.06
panel.BorderSizePixel = 0
panel.Visible = false
panel.ZIndex = 25
panel.Parent = gui
redondear(panel, 12)
borde(panel, 2, Color3.fromRGB(150, 120, 220), 0.2)

local titulo = texto(panel, "RENACER", UDim2.fromOffset(16, 10), UDim2.new(1, -72, 0, 30), DORADO, FUENTE)

local botonCerrar = Instance.new("TextButton")
botonCerrar.Name = "Cerrar"
botonCerrar.AnchorPoint = Vector2.new(1, 0)
botonCerrar.Position = UDim2.new(1, -12, 0, 12)
botonCerrar.Size = UDim2.fromOffset(32, 28)
botonCerrar.BackgroundColor3 = Color3.fromRGB(214, 96, 84)
botonCerrar.BorderSizePixel = 0
botonCerrar.Text = "X"
botonCerrar.FontFace = FUENTE
botonCerrar.TextColor3 = Color3.fromRGB(255, 240, 235)
botonCerrar.TextScaled = true
botonCerrar.ZIndex = 26
botonCerrar.Parent = panel
redondear(botonCerrar, 7)
borde(botonCerrar, 2)

local lblRebirths = texto(panel, "REBIRTHS 0", UDim2.fromOffset(16, 48), UDim2.new(1, -32, 0, 24), TEXTO, FUENTE)
local lblMulti = texto(panel, "MULTIPLICADOR  x1.00", UDim2.fromOffset(16, 76), UDim2.new(1, -32, 0, 20), Color3.fromRGB(198, 184, 240), FUENTE_SUAVE)

local separador = Instance.new("Frame")
separador.BackgroundColor3 = Color3.fromRGB(70, 66, 82)
separador.BorderSizePixel = 0
separador.Position = UDim2.fromOffset(16, 106)
separador.Size = UDim2.new(1, -32, 0, 2)
separador.Parent = panel

local lblCoste = texto(panel, "COSTE: 1,000 ORO", UDim2.fromOffset(16, 116), UDim2.new(1, -32, 0, 22), DORADO, FUENTE)

local barraFondo = Instance.new("Frame")
barraFondo.BackgroundColor3 = Color3.fromRGB(48, 44, 56)
barraFondo.BorderSizePixel = 0
barraFondo.Position = UDim2.fromOffset(16, 144)
barraFondo.Size = UDim2.new(1, -32, 0, 12)
barraFondo.Parent = panel
redondear(barraFondo, 5)

local relleno = Instance.new("Frame")
relleno.Name = "Relleno"
relleno.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
relleno.BorderSizePixel = 0
relleno.Size = UDim2.fromScale(0, 1)
relleno.Parent = barraFondo
redondear(relleno, 5)
local gradiente = Instance.new("UIGradient")
gradiente.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120), Color3.fromRGB(226, 148, 40))
gradiente.Rotation = 90
gradiente.Parent = relleno

local lblFalta = texto(panel, "Te faltan 1,000 de oro", UDim2.fromOffset(16, 160), UDim2.new(1, -32, 0, 18), GRIS, FUENTE_SUAVE)

local avisoPanel = texto(
	panel,
	"Se reinician Nivel, XP, Fuerza, mejoras y materiales.\nConservas el oro sobrante, las misiones, el pase y tus Rebirths.",
	UDim2.fromOffset(16, 182),
	UDim2.new(1, -32, 0, 56),
	GRIS,
	FUENTE_SUAVE
)
avisoPanel.TextWrapped = true
avisoPanel.TextYAlignment = Enum.TextYAlignment.Top

local botonRenacer = Instance.new("TextButton")
botonRenacer.Name = "Renacer"
botonRenacer.Position = UDim2.fromOffset(16, 244)
botonRenacer.Size = UDim2.new(1, -32, 0, 36)
botonRenacer.BackgroundColor3 = Color3.fromRGB(96, 92, 104)
botonRenacer.BorderSizePixel = 0
botonRenacer.Text = "RENACER"
botonRenacer.FontFace = FUENTE
botonRenacer.TextColor3 = TEXTO
botonRenacer.TextScaled = true
botonRenacer.ZIndex = 26
botonRenacer.Parent = panel
redondear(botonRenacer, 8)
borde(botonRenacer, 2)

--------------------------------------------------------------------------------
-- Banner de celebracion
--------------------------------------------------------------------------------

local banner = Instance.new("TextLabel")
banner.Name = "BannerRebirth"
banner.AnchorPoint = Vector2.new(0.5, 0.5)
banner.Position = UDim2.fromScale(0.5, 0.35)
banner.Size = UDim2.fromOffset(420, 90)
banner.BackgroundTransparency = 1
banner.FontFace = FUENTE
banner.Text = ""
banner.TextColor3 = DORADO
banner.TextScaled = true
banner.TextStrokeTransparency = 0
banner.TextStrokeColor3 = Color3.new(0, 0, 0)
banner.TextTransparency = 1
banner.ZIndex = 40
banner.Parent = gui

--------------------------------------------------------------------------------
-- Refresco de la interfaz
--------------------------------------------------------------------------------

local function refrescar()
	local precio = math.max(0, datos.coste)
	local alcanza = datos.oro >= precio
	local fraccion = if precio > 0 then math.clamp(datos.oro / precio, 0, 1) else 1

	botonAbrir.Text = "REBIRTH " .. datos.rebirths
	lblRebirths.Text = "REBIRTHS " .. datos.rebirths
	lblMulti.Text = string.format("MULTIPLICADOR  x%.2f", datos.multiplicador)
	lblCoste.Text = "COSTE: " .. miles(precio) .. " ORO"
	lblCoste.TextColor3 = if alcanza then VERDE else ROJO
	lblFalta.Text = if alcanza
		then "Listo para renacer"
		else "Te faltan " .. miles(precio - datos.oro) .. " de oro"
	lblFalta.TextColor3 = if alcanza then VERDE else GRIS

	TweenService:Create(relleno, TweenInfo.new(0.25, Enum.EasingStyle.Quad), {
		Size = UDim2.fromScale(fraccion, 1),
	}):Play()

	botonRenacer.BackgroundColor3 = if alcanza then DORADO else Color3.fromRGB(96, 92, 104)
	botonRenacer.TextColor3 = if alcanza then Color3.fromRGB(28, 22, 12) else TEXTO

	if not confirmando then
		botonRenacer.Text = if alcanza then "RENACER" else "FALTAN " .. miles(precio - datos.oro) .. " ORO"
	end
end

local function aplicarEstado(nuevo: any)
	if type(nuevo) ~= "table" then
		return
	end
	if type(nuevo.rebirths) == "number" then
		datos.rebirths = nuevo.rebirths
	end
	if type(nuevo.coste) == "number" then
		datos.coste = nuevo.coste
	end
	if type(nuevo.multiplicador) == "number" then
		datos.multiplicador = nuevo.multiplicador
	end
	if type(nuevo.oro) == "number" then
		datos.oro = nuevo.oro
	end
	tieneEstado = true
	if panel.Visible then
		refrescar()
	else
		botonAbrir.Text = "REBIRTH " .. datos.rebirths
	end
end

local function mostrarBanner(rebirths: number, mult: number)
	banner.Text = string.format("¡REBIRTH %d!\nMultiplicador x%.2f", rebirths, mult)
	banner.TextTransparency = 0
	banner.Size = UDim2.fromOffset(320, 70)
	TweenService:Create(banner, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Size = UDim2.fromOffset(460, 100),
	}):Play()
	task.delay(2.6, function()
		TweenService:Create(banner, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
	end)
end

--------------------------------------------------------------------------------
-- Interaccion
--------------------------------------------------------------------------------

local function abrirPanel()
	panel.Visible = true
	if not tieneEstado then
		PedirEstadoRebirth:FireServer()
	end
	refrescar()
end

botonAbrir.Activated:Connect(function()
	if panel.Visible then
		panel.Visible = false
	else
		abrirPanel()
	end
end)

botonCerrar.Activated:Connect(function()
	panel.Visible = false
end)

botonRenacer.Activated:Connect(function()
	if not panel.Visible then
		return
	end
	if datos.oro < datos.coste then
		refrescar()
		return
	end

	if not confirmando then
		confirmando = true
		botonRenacer.Text = "¿SEGURO? OTRA VEZ"
		botonRenacer.BackgroundColor3 = Color3.fromRGB(214, 96, 84)
		botonRenacer.TextColor3 = Color3.fromRGB(255, 240, 235)
		task.delay(4, function()
			if confirmando then
				confirmando = false
				refrescar()
			end
		end)
		return
	end

	confirmando = false
	botonRenacer.Text = "PROCESANDO..."
	botonRenacer.BackgroundColor3 = Color3.fromRGB(96, 92, 104)
	botonRenacer.TextColor3 = TEXTO
	SolicitarRebirth:FireServer()

	-- Si el servidor rechaza la solicitud, el boton vuelve a su estado normal.
	task.delay(3, function()
		if panel.Visible and not confirmando then
			refrescar()
		end
	end)
end)

--------------------------------------------------------------------------------
-- Remotes
--------------------------------------------------------------------------------

EstadoRebirth.OnClientEvent:Connect(aplicarEstado)

RebirthCompletado.OnClientEvent:Connect(function(nuevo: any)
	aplicarEstado(nuevo)
	confirmando = false
	panel.Visible = true
	refrescar()
	if type(nuevo) == "table" and type(nuevo.rebirths) == "number" then
		mostrarBanner(nuevo.rebirths, tonumber(nuevo.multiplicador) or 1)
	end
end)

--------------------------------------------------------------------------------
-- leaderstats y atributos (refresco inmediato entre respuestas del servidor)
--------------------------------------------------------------------------------

task.spawn(function()
	local stats = player:WaitForChild("leaderstats", 30)
	if not stats then
		return
	end

	local vOro = stats:WaitForChild("Oro", 10)
	if vOro and vOro:IsA("IntValue") then
		datos.oro = vOro.Value
		vOro.Changed:Connect(function()
			datos.oro = vOro.Value
			if panel.Visible then
				refrescar()
			end
		end)
	end

	local vRebirths = stats:WaitForChild("Rebirths", 30)
	if vRebirths and vRebirths:IsA("IntValue") then
		datos.rebirths = vRebirths.Value
		vRebirths.Changed:Connect(function()
			datos.rebirths = vRebirths.Value
			if panel.Visible then
				refrescar()
			else
				botonAbrir.Text = "REBIRTH " .. datos.rebirths
			end
		end)
	end

	local function desdeAtributos()
		local r = player:GetAttribute("Rebirths")
		local c = player:GetAttribute("CosteRebirth")
		local m = player:GetAttribute("MultiplicadorRebirth")
		if type(r) == "number" then
			datos.rebirths = r
		end
		if type(c) == "number" then
			datos.coste = c
		end
		if type(m) == "number" then
			datos.multiplicador = m
		end
		if type(r) == "number" and type(c) == "number" then
			tieneEstado = true
		end
		if panel.Visible then
			refrescar()
		end
	end

	desdeAtributos()
	for _, nombre in ipairs({ "Rebirths", "CosteRebirth", "MultiplicadorRebirth" }) do
		player:GetAttributeChangedSignal(nombre):Connect(desdeAtributos)
	end

	refrescar()
end)

refrescar()

-- Peticion inicial y un reintento por si el servidor aun no habia terminado.
task.delay(0.5, function()
	PedirEstadoRebirth:FireServer()
end)
task.delay(3, function()
	if not tieneEstado then
		PedirEstadoRebirth:FireServer()
	end
end)

```

---

## ARCHIVO: src/Server/SistemaRebirth.server.lua

```luau
--!strict
-- Sistema de Rebirth (servidor).
--
-- - Valida el coste en el servidor (nunca confia en el cliente).
-- - Reinicia el progreso de combate/economia y suma +1 a leaderstats.Rebirths.
-- - Aplica un multiplicador de Oro y XP (atributos en el jugador).
-- - Guarda el contador en su PROPIO DataStore. No toca el guardado de
--   EstadisticasJugador (Nivel, Oro, Fuerza, XP y Perfil siguen igual).
--
-- Si el DataStore no esta disponible (por ejemplo en Studio sin acceso a API),
-- el sistema funciona en memoria y NO guarda, para no sobrescribir datos reales.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local SolicitarRebirth = Remotes:WaitForChild("SolicitarRebirth") :: RemoteEvent
local PedirEstadoRebirth = Remotes:WaitForChild("PedirEstadoRebirth") :: RemoteEvent
local EstadoRebirth = Remotes:WaitForChild("EstadoRebirth") :: RemoteEvent
local RebirthCompletado = Remotes:WaitForChild("RebirthCompletado") :: RemoteEvent
local Aviso = Remotes:WaitForChild("Aviso") :: RemoteEvent

--------------------------------------------------------------------------------
-- Configuracion
--------------------------------------------------------------------------------

local COSTE_BASE = 1000        -- Coste del primer Rebirth.
local FACTOR_COSTE = 1.6       -- Cada Rebirth multiplica el coste por 1.6.
local MULT_POR_REBIRTH = 0.25  -- +25% de Oro y XP por cada Rebirth.
local MULT_MAXIMO = 25         -- Tope del multiplicador (x25).
local ENFRIAMIENTO = 4         -- Segundos entre solicitudes del mismo jugador.
local ESPERA_DATOS = 30        -- Maximo a esperar la carga de EstadisticasJugador.

local store = DataStoreService:GetDataStore("RebirthsJugador_v1")

type Estado = {
	rebirths: number,
	cargado: boolean,
	guardando: boolean,
	ultimo: number,
	ultimoEstado: number,
	oroAnterior: number,
	vidaXP: number,
}

local estados: { [Player]: Estado } = {}
local bonusActivo: { [Player]: boolean } = {}
local revisionPendiente: { [Player]: boolean } = {}

local function estadoDe(player: Player): Estado
	local e = estados[player]
	if e then
		return e
	end
	e = {
		rebirths = 0,
		cargado = false,
		guardando = false,
		ultimo = -math.huge,
		ultimoEstado = -math.huge,
		oroAnterior = 0,
		vidaXP = 0,
	}
	estados[player] = e
	return e
end

local function clave(player: Player): string
	return "jugador_" .. player.UserId
end

local function stat(player: Player, nombre: string): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild(nombre)
	if v and v:IsA("IntValue") then
		return v
	end
	return nil
end

local function valorStat(player: Player, nombre: string): number
	local v = stat(player, nombre)
	return if v then v.Value else 0
end

local function coste(rebirths: number): number
	return math.floor(COSTE_BASE * FACTOR_COSTE ^ rebirths)
end

local function multiplicador(rebirths: number): number
	return math.min(MULT_MAXIMO, 1 + MULT_POR_REBIRTH * rebirths)
end

-- XP "de por vida": sumar los umbrales ya superados mas el XP actual. Asi el
-- multiplicador se calcula bien aunque EstadisticasJugador reinicie el XP al
-- subir de nivel.
local function vidaTotal(nivel: number, xp: number): number
	local n = math.max(1, math.floor(nivel))
	return 100 * (n - 1) * n // 2 + xp
end

local function publicarAtributos(player: Player, rebirths: number)
	player:SetAttribute("Rebirths", rebirths)
	player:SetAttribute("CosteRebirth", coste(rebirths))
	player:SetAttribute("MultiplicadorRebirth", multiplicador(rebirths))
end

local function enviarEstado(player: Player)
	local rebirths = valorStat(player, "Rebirths")
	EstadoRebirth:FireClient(player, {
		rebirths = rebirths,
		coste = coste(rebirths),
		multiplicador = multiplicador(rebirths),
		oro = valorStat(player, "Oro"),
	})
end

--------------------------------------------------------------------------------
-- leaderstats.Rebirths
--------------------------------------------------------------------------------

local function asegurarRebirths(player: Player): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = player:WaitForChild("leaderstats", ESPERA_DATOS) :: Folder?
	end
	if not stats then
		return nil
	end

	local existente = stats:FindFirstChild("Rebirths")
	if existente then
		if existente:IsA("IntValue") then
			return existente
		end
		warn("[Rebirth] leaderstats.Rebirths existe pero no es un IntValue; no se modifica.")
		return nil
	end

	local valor = Instance.new("IntValue")
	valor.Name = "Rebirths"
	valor.Value = 0
	valor.Parent = stats
	return valor
end

--------------------------------------------------------------------------------
-- DataStore
--------------------------------------------------------------------------------

local function cargar(player: Player): boolean
	local e = estadoDe(player)
	local ok, datos = pcall(function()
		return store:GetAsync(clave(player))
	end)

	if not ok then
		e.cargado = false
		-- No se toca e.rebirths: si ya habia un contador en memoria (por ejemplo
		-- tras renacer en una sesion sin DataStore), debe conservarse.
		warn(
			"[Rebirth] No se pudieron cargar los Rebirths de "
				.. player.Name
				.. ": "
				.. tostring(datos)
				.. " | Se jugara en memoria y NO se guardara para no sobrescribir datos reales."
		)
	else
		local n = 0
		if type(datos) == "number" then
			n = datos
		elseif type(datos) == "table" then
			local guardado = datos.rebirths
			if type(guardado) == "number" then
				n = guardado
			end
		end
		e.rebirths = math.max(0, math.floor(n))
		e.cargado = true
		print(string.format("[Rebirth] Cargados %d Rebirths para %s", e.rebirths, player.Name))
	end

	local valor = asegurarRebirths(player)
	if valor and ok then
		valor.Value = e.rebirths
	end
	publicarAtributos(player, e.rebirths)
	return e.cargado
end

local function guardar(player: Player)
	local e = estados[player]
	if not e then
		return
	end
	if not e.cargado then
		-- Sin carga fiable no se escribe: podriamos borrar un contador real.
		warn("[Rebirth] " .. player.Name .. " no tiene datos cargados; no se guarda.")
		return
	end
	if e.guardando then
		return
	end

	local valor = stat(player, "Rebirths")
	if valor then
		e.rebirths = valor.Value
	end

	e.guardando = true
	local ok, err = pcall(function()
		store:SetAsync(clave(player), {
			rebirths = e.rebirths,
			actualizado = os.time(),
		})
	end)
	e.guardando = false

	if ok then
		print(string.format("[Rebirth] Guardados %d Rebirths de %s", e.rebirths, player.Name))
	else
		warn("[Rebirth] No se pudieron guardar los Rebirths de " .. player.Name .. ": " .. tostring(err))
	end
end

--------------------------------------------------------------------------------
-- Multiplicador de Oro y XP
--------------------------------------------------------------------------------

local function conectarBonusOro(player: Player)
	local vOro = stat(player, "Oro")
	if not vOro then
		return
	end

	local e = estadoDe(player)
	e.oroAnterior = vOro.Value

	vOro.Changed:Connect(function()
		local actual = vOro.Value
		local previo = e.oroAnterior
		e.oroAnterior = actual

		if bonusActivo[player] or actual <= previo then
			return
		end

		local mult = player:GetAttribute("MultiplicadorRebirth") or 1
		if mult <= 1 then
			return
		end

		local extra = math.floor((actual - previo) * (mult - 1) + 1e-6)
		if extra <= 0 then
			return
		end

		bonusActivo[player] = true
		vOro.Value = actual + extra
		e.oroAnterior = vOro.Value
		bonusActivo[player] = nil
	end)
end

local function conectarBonusXP(player: Player)
	local vXP = stat(player, "XP")
	local vNivel = stat(player, "Nivel")
	if not vXP or not vNivel then
		return
	end

	local e = estadoDe(player)
	e.vidaXP = vidaTotal(vNivel.Value, vXP.Value)

	local function revisar()
		local vida = vidaTotal(vNivel.Value, vXP.Value)
		local previa = e.vidaXP
		e.vidaXP = vida

		if bonusActivo[player] or vida <= previa then
			return
		end

		local mult = player:GetAttribute("MultiplicadorRebirth") or 1
		if mult <= 1 then
			return
		end

		local extra = math.floor((vida - previa) * (mult - 1) + 1e-6)
		if extra <= 0 then
			return
		end

		bonusActivo[player] = true
		vXP.Value += extra
		e.vidaXP = vidaTotal(vNivel.Value, vXP.Value)
		bonusActivo[player] = nil
	end

	-- Se aplaza: al subir de nivel, EstadisticasJugador baja el XP y sube el
	-- Nivel por separado. Comprobar en diferido evita bonificar esos pasos
	-- intermedios como si fueran XP ganado.
	local function programar()
		if revisionPendiente[player] then
			return
		end
		revisionPendiente[player] = true
		task.defer(function()
			revisionPendiente[player] = nil
			if player.Parent then
				revisar()
			end
		end)
	end

	vXP.Changed:Connect(programar)
	vNivel.Changed:Connect(programar)
end

--------------------------------------------------------------------------------
-- Rebirth
--------------------------------------------------------------------------------

local function reiniciarProgreso(player: Player)
	local stats = player:FindFirstChild("leaderstats")
	if stats then
		local nivel = stats:FindFirstChild("Nivel")
		if nivel and nivel:IsA("IntValue") then
			nivel.Value = 1
		end
		local xp = stats:FindFirstChild("XP")
		if xp and xp:IsA("IntValue") then
			xp.Value = 0
		end
		local fuerza = stats:FindFirstChild("Fuerza")
		if fuerza and fuerza:IsA("IntValue") then
			fuerza.Value = 10
		end
	end

	-- Misiones (MisionMercader / MisionCazador) y PaseReclamado se conservan
	-- a proposito: no forman parte del progreso de combate.
	local perfil = player:FindFirstChild("Perfil")
	if perfil then
		local reinicio: { [string]: number } = {
			Estamina = 1,
			Defensa = 1,
			Afilado = 1,
			Savia = 0,
			Cuarzo = 0,
			Tela = 0,
		}
		for nombre, valor in pairs(reinicio) do
			local v = perfil:FindFirstChild(nombre)
			if v and v:IsA("IntValue") then
				v.Value = valor
			end
		end
	end

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Health = humanoid.MaxHealth
	end
end

local function hacerRebirth(player: Player)
	local e = estadoDe(player)
	local ahora = os.clock()
	if ahora - e.ultimo < ENFRIAMIENTO then
		return
	end
	e.ultimo = ahora

	local vRebirths = stat(player, "Rebirths")
	local vOro = stat(player, "Oro")
	if not vRebirths or not vOro then
		Aviso:FireClient(player, "Tus estadisticas aun se estan cargando. Intentalo de nuevo en un momento.")
		return
	end

	-- Reintento de carga si el primer intento fallo (fallo temporal de red).
	if not e.cargado then
		cargar(player)
	end

	local actuales = vRebirths.Value
	local precio = coste(actuales)
	if vOro.Value < precio then
		Aviso:FireClient(player, string.format("Necesitas %d Oro para renacer (tienes %d).", precio, vOro.Value))
		enviarEstado(player)
		return
	end

	-- 1) Cobrar. 2) Reiniciar. 3) Sumar el Rebirth (el orden importa porque
	-- el XP/Nivel reiniciados no deben bonificar Oro por error).
	vOro.Value -= precio
	reiniciarProgreso(player)
	vRebirths.Value = actuales + 1

	local nuevos = vRebirths.Value
	local mult = multiplicador(nuevos)
	local precioSiguiente = coste(nuevos)
	publicarAtributos(player, nuevos)

	Aviso:FireClient(
		player,
		string.format("¡Rebirth %d! Multiplicador x%.2f · Proximo coste %d Oro", nuevos, mult, precioSiguiente)
	)
	RebirthCompletado:FireClient(player, {
		rebirths = nuevos,
		coste = precioSiguiente,
		multiplicador = mult,
		oro = vOro.Value,
	})
	enviarEstado(player)

	print(string.format("[Rebirth] %s renacio: total %d, multiplicador x%.2f", player.Name, nuevos, mult))
	task.spawn(guardar, player)
end

--------------------------------------------------------------------------------
-- Ciclo de vida
--------------------------------------------------------------------------------

local function alEntrar(player: Player)
	estadoDe(player)

	local valor = asegurarRebirths(player)
	if not valor then
		warn("[Rebirth] No se pudo crear leaderstats.Rebirths para " .. player.Name)
		return
	end

	cargar(player)

	-- Espera a que EstadisticasJugador aplique los valores del DataStore antes
	-- de tomar la referencia de Oro/XP (si no, el Oro cargado se multiplicaria).
	local inicio = os.clock()
	while player.Parent and player:GetAttribute("DatosCargados") ~= true and os.clock() - inicio < ESPERA_DATOS do
		task.wait(0.25)
	end
	if not player.Parent then
		return
	end

	conectarBonusOro(player)
	conectarBonusXP(player)

	valor.Changed:Connect(function()
		local e = estadoDe(player)
		e.rebirths = valor.Value
		publicarAtributos(player, valor.Value)
		enviarEstado(player)
	end)

	task.delay(2, function()
		if player.Parent then
			enviarEstado(player)
		end
	end)
end

SolicitarRebirth.OnServerEvent:Connect(hacerRebirth)

PedirEstadoRebirth.OnServerEvent:Connect(function(player: Player)
	local e = estadoDe(player)
	local ahora = os.clock()
	if ahora - e.ultimoEstado < 1 then
		return
	end
	e.ultimoEstado = ahora
	enviarEstado(player)
end)

Players.PlayerAdded:Connect(alEntrar)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(alEntrar, player)
end

Players.PlayerRemoving:Connect(function(player: Player)
	guardar(player)
	estados[player] = nil
	bonusActivo[player] = nil
	revisionPendiente[player] = nil
end)

game:BindToClose(function()
	for _, player in ipairs(Players:GetPlayers()) do
		guardar(player)
	end
	task.wait(1)
end)

```

---

## ARCHIVO: src/ServerStorage/HerramientasMapa/ConstruirMapaMedieval_Completo.lua

```luau
--[[==========================================================================
  MAPA MEDIEVAL COMPLETO v8  (Luau - ejecutar en Command Bar o via execute_luau, modo Edit)
  Crea Workspace.MapaMedieval. Todas las piezas Anchored = true.

  Cambios v2-v7:
   - 14 tipos de flores silvestres mezcladas con la hierba fuera del pavimento.
   - Caminos principales alargados hasta los bordes y brazos secundarios de manzana.
   - Dos puentes secundarios en Z = +-110.
   - Farolas pegadas al borde de caminos con separacion minima de 50 studs.

  Cambios v8:
   - ZonaTela en PradoOeste (nodos de tela, arboles con telaranas solo en algunos y Aranas).
   - ZonaCuarzo (formaciones rocosas alternando con/sin cuarzo y Golems).
   - ZonaSavia (arboles con savia colgante solo en algunos, recoleccion y Guardianes de Savia).
   - ZonaBosque (agrupacion densa de arboles variados, arbustos y Lobos).
   - Todos los enemigos con Model, Humanoid, HumanoidRootPart apoyado en el suelo y BillboardGui de vida.
============================================================================]]

local Workspace = game:GetService("Workspace")
local Lighting = game:GetService("Lighting")

-- ============================================================================
-- 0. LIMPIEZA AUTOMATICA
-- ============================================================================
if Workspace:FindFirstChild("MapaMedieval") then
	Workspace.MapaMedieval:Destroy()
end
for _, o in ipairs(Workspace:GetDescendants()) do
	if o.Parent and (o:IsA("SpawnLocation") or (o.Name == "Baseplate" and o:IsA("BasePart"))) then
		o:Destroy()
	end
end
for _, c in ipairs(Lighting:GetChildren()) do
	if string.sub(c.Name, 1, 3) == "MM_" then c:Destroy() end
end

-- ============================================================================
-- 1. UTILIDADES
-- ============================================================================
local PI, rad, sin, cos, sqrt, floor = math.pi, math.rad, math.sin, math.cos, math.sqrt, math.floor
local V3, CF = Vector3.new, CFrame.new
local rng = Random.new(7712)
local function rnd(a, b) return rng:NextNumber(a, b) end
local function rndI(a, b) return rng:NextInteger(a, b) end
local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
local function varia(c, d)
	d = d or 10
	local function k(v) return math.clamp(floor(v * 255 + rnd(-d, d)), 0, 255) end
	return Color3.fromRGB(k(c.R), k(c.G), k(c.B))
end

local MAT = Enum.Material
local COL = {
	Hierba = rgb(98, 158, 74), Arena = rgb(207, 182, 130), Agua = rgb(55, 150, 220),
	Roca = rgb(120, 120, 124), RocaOscura = rgb(88, 88, 94), RocaClara = rgb(150, 148, 142),
	Adoquin = rgb(125, 123, 118), AdoquinClaro = rgb(150, 146, 138),
	Pizarra = rgb(92, 96, 104), PizarraOscura = rgb(70, 74, 82),
	Madera = rgb(150, 106, 66), MaderaClara = rgb(176, 132, 86), MaderaOscura = rgb(72, 46, 28),
	Crema = rgb(238, 228, 200), Hierro = rgb(44, 44, 50), Dorado = rgb(220, 170, 60),
	LuzCalida = rgb(255, 196, 120), VentanaLuz = rgb(255, 168, 84), Fuego = rgb(255, 120, 30),
	Tierra = rgb(92, 74, 56), MuroCastillo = rgb(132, 130, 124), MuroClaro = rgb(146, 144, 138),
	Torre = rgb(122, 120, 116), TejadoTorre = rgb(150, 48, 40),
	Rojo = rgb(170, 36, 40), Azul = rgb(40, 70, 150), Verde = rgb(40, 110, 60),
	Tela = rgb(236, 236, 242), TelaSeda = rgb(214, 218, 228),
	Cuarzo = rgb(238, 206, 248), CuarzoBrillo = rgb(250, 230, 255),
	Savia = rgb(238, 162, 34), SaviaBrillo = rgb(255, 194, 62),
}
local PIEDRAS = {
	rgb(128, 126, 122), rgb(110, 108, 104), rgb(140, 132, 120), rgb(120, 110, 98),
	rgb(100, 98, 96), rgb(146, 140, 134), rgb(116, 104, 92),
}
local function colPiedra() return PIEDRAS[rndI(1, #PIEDRAS)] end
local VERDES = { rgb(70, 140, 60), rgb(55, 120, 50), rgb(95, 155, 65), rgb(80, 130, 45), rgb(110, 150, 70) }
local HOJAS = { rgb(56, 118, 52), rgb(44, 98, 44), rgb(72, 132, 56), rgb(62, 112, 46), rgb(48, 88, 52) }

-- Catorce tipos de flor silvestre (formas y colores distintos)
local TIPOS_FLOR = {
	{ nombre = "Margarita",   color = rgb(248, 246, 236), centro = rgb(246, 205, 62),  forma = "disco",   tam = 0.52, alto = 0.62 },
	{ nombre = "Amapola",     color = rgb(212, 48, 56),   centro = rgb(45, 36, 30),    forma = "disco",   tam = 0.56, alto = 0.70 },
	{ nombre = "Aciano",      color = rgb(92, 132, 226),  centro = rgb(232, 228, 242), forma = "disco",   tam = 0.48, alto = 0.66 },
	{ nombre = "Girasol",     color = rgb(246, 190, 48),  centro = rgb(92, 62, 36),    forma = "disco",   tam = 0.72, alto = 1.05 },
	{ nombre = "Lavanda",     color = rgb(152, 118, 216), centro = nil,                forma = "espiga",  tam = 0.30, alto = 0.95 },
	{ nombre = "Campanilla",  color = rgb(106, 166, 236), centro = nil,                forma = "campana", tam = 0.34, alto = 0.80 },
	{ nombre = "Tulipan",     color = rgb(226, 96, 120),  centro = nil,                forma = "copa",    tam = 0.42, alto = 0.72 },
	{ nombre = "Nomeolvides", color = rgb(124, 172, 242), centro = rgb(250, 242, 186), forma = "racimo",  tam = 0.24, alto = 0.55 },
	{ nombre = "Dienteledon", color = rgb(252, 220, 64),  centro = rgb(180, 140, 40),  forma = "disco",   tam = 0.50, alto = 0.58 },
	{ nombre = "Lirio",       color = rgb(244, 240, 252), centro = rgb(240, 194, 70),  forma = "disco",   tam = 0.76, alto = 0.92 },
	{ nombre = "Verbena",     color = rgb(226, 116, 196), centro = rgb(250, 226, 180), forma = "racimo",  tam = 0.22, alto = 0.68 },
	{ nombre = "Azafran",     color = rgb(178, 116, 218), centro = rgb(238, 208, 92),  forma = "copa",    tam = 0.38, alto = 0.74 },
	{ nombre = "Cardo",       color = rgb(112, 84, 184),  centro = nil,                forma = "espiga",  tam = 0.34, alto = 1.10 },
	{ nombre = "Amarilis",    color = rgb(242, 108, 92),  centro = nil,                forma = "campana", tam = 0.38, alto = 0.86 },
}

local PLAZA = { x = -90, z = 0 }

-- Tramos de camino: se usan para dibujar y para que la vegetacion y zonas no los invadan
local SEGMENTOS_CAMINO = {
	-- Caminos principales (ancho 11), alargados hasta los bordes del mapa
	{ ax = -396, az = 0, bx = -116.5, bz = 0, ancho = 11 },
	{ ax = -63.5, az = 0, bx = -26, bz = 0, ancho = 11 },
	{ ax = 26, az = 0, bx = 396, bz = 0, ancho = 11 },
	{ ax = -90, az = 26.5, bx = -90, bz = 396, ancho = 11 },
	{ ax = -90, az = -26.5, bx = -90, bz = -396, ancho = 11 },
	-- Brazos secundarios (ancho 8): manzanas donde irian las casas medievales
	{ ax = -280, az = 110, bx = -20, bz = 110, ancho = 8 },
	{ ax = -280, az = -110, bx = -20, bz = -110, ancho = 8 },
	{ ax = -170, az = -240, bx = -170, bz = 240, ancho = 8 },
	{ ax = -260, az = -240, bx = -260, bz = 240, ancho = 8 },
	{ ax = 20, az = 110, bx = 280, bz = 110, ancho = 8 },
	{ ax = 20, az = -110, bx = 280, bz = -110, ancho = 8 },
	{ ax = 130, az = -240, bx = 130, bz = 240, ancho = 8 },
	{ ax = 240, az = -240, bx = 240, bz = 240, ancho = 8 },
}

local function carpeta(padre, nombre)
	local f = Instance.new("Folder")
	f.Name = nombre
	f.Parent = padre
	return f
end

-- Zonas ocupadas (para repartir vegetacion y estructuras sin pisar nada)
local OCUP = {}
local function ocupar(x, z, r) OCUP[#OCUP + 1] = { x, z, r } end

local function distSeg(px, pz, ax, az, bx, bz)
	local dx, dz = bx - ax, bz - az
	local l2 = dx * dx + dz * dz
	local t = 0
	if l2 > 0 then
		t = ((px - ax) * dx + (pz - az) * dz) / l2
		t = math.clamp(t, 0, 1)
	end
	local cx, cz = ax + dx * t, az + dz * t
	local ex, ez = px - cx, pz - cz
	return sqrt(ex * ex + ez * ez)
end

local function libre(x, z, m)
	m = m or 0
	-- Fuera de la pradera central (montanas y borde del mapa)
	if math.abs(x) > 296 or math.abs(z) > 296 then return false end
	-- Rio
	if math.abs(x) < 20 + m then return false end
	-- Puentes y accesos (principal y los dos secundarios)
	if math.abs(x) < 29 + m and math.abs(z) < 10 + m then return false end
	if math.abs(x) < 29 + m and math.abs(math.abs(z) - 110) < 10 + m then return false end
	-- Plaza (sin flores ni estructuras dentro)
	local dxp, dzp = x - PLAZA.x, z - PLAZA.z
	if dxp * dxp + dzp * dzp < (32 + m) * (32 + m) then return false end
	-- Caminos y un margen ancho a ambos lados
	for _, s in ipairs(SEGMENTOS_CAMINO) do
		if distSeg(x, z, s.ax, s.az, s.bx, s.bz) < s.ancho * 0.5 + 2.0 + m then
			return false
		end
	end
	for _, o in ipairs(OCUP) do
		local dx, dz = x - o[1], z - o[2]
		local r = o[3] + m
		if dx * dx + dz * dz < r * r then return false end
	end
	return true
end

-- Pieza base: SIEMPRE anclada
local function parte(padre, nombre, tam, pos, mat, color, extra)
	local p = Instance.new("Part")
	p.Name = nombre
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if extra and extra.Shape then p.Shape = extra.Shape end
	p.Size = tam
	if typeof(pos) == "CFrame" then p.CFrame = pos else p.Position = pos end
	p.Material = mat
	p.Color = color
	if extra then
		for k, v in pairs(extra) do
			if k ~= "Shape" then p[k] = v end
		end
	end
	p.Parent = padre
	return p
end

-- Cilindro con eje vertical (cf = centro)
local function cilindroCF(padre, nombre, cf, radio, alto, mat, color, extra)
	local e = { Shape = Enum.PartType.Cylinder }
	if extra then for k, v in pairs(extra) do e[k] = v end end
	return parte(padre, nombre, V3(alto, radio * 2, radio * 2), cf * CFrame.Angles(0, 0, PI / 2), mat, color, e)
end
local function cilindro(padre, nombre, centro, radio, alto, mat, color, extra)
	return cilindroCF(padre, nombre, CF(centro), radio, alto, mat, color, extra)
end
local function esfera(padre, nombre, centro, diam, mat, color, extra)
	local e = { Shape = Enum.PartType.Ball }
	if extra then for k, v in pairs(extra) do e[k] = v end end
	return parte(padre, nombre, V3(diam, diam, diam), CF(centro), mat, color, e)
end

-- Barra entre dos puntos (X = canto lateral, Y = grosor, Z = largo). base opcional (coords locales)
local function segmento(padre, nombre, a, b, sx, sy, mat, color, extra, solape, base)
	local mid = (a + b) / 2
	local len = (b - a).Magnitude + (solape or 0)
	local cf = CFrame.lookAt(mid, b)
	if base then cf = base * cf end
	return parte(padre, nombre, V3(sx, sy, len), cf, mat, color, extra)
end

-- Anillo de bloques tangenciales alrededor de un centro
local function anillo(padre, nombre, centro, radio, n, alto, grosor, mat, color, extra)
	local largo = 2 * radio * math.tan(PI / n) + 0.08
	for i = 1, n do
		local a = (i / n) * 2 * PI
		local pos = V3(centro.X + cos(a) * radio, centro.Y, centro.Z + sin(a) * radio)
		parte(padre, nombre .. i, V3(largo, alto, grosor),
			CFrame.lookAt(pos, V3(centro.X, pos.Y, centro.Z)), mat, color, extra)
	end
end

local function luz(padre, color, brillo, rango)
	local l = Instance.new("PointLight")
	l.Name = "Luz"
	l.Color = color
	l.Brightness = brillo
	l.Range = rango
	l.Shadows = false
	l.Parent = padre
	return l
end
local function fuego(padre, tam, calor)
	local f = Instance.new("Fire")
	f.Name = "Fuego"
	f.Size = tam
	f.Heat = calor
	f.Color = rgb(255, 150, 40)
	f.SecondaryColor = rgb(200, 40, 20)
	f.Parent = padre
	return f
end

local function soldar(a, b)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = a
	return w
end

-- Barril (cf en el suelo, eje vertical)
local function barril(padre, cf)
	cilindroCF(padre, "Barril", cf * CF(0, 0.95, 0), 0.85, 2.1, MAT.WoodPlanks, COL.Madera)
	cilindroCF(padre, "Aro", cf * CF(0, 0.55, 0), 0.9, 0.18, MAT.Metal, COL.Hierro)
	cilindroCF(padre, "Aro", cf * CF(0, 1.5, 0), 0.9, 0.18, MAT.Metal, COL.Hierro)
	cilindroCF(padre, "Tapa", cf * CF(0, 2.02, 0), 0.78, 0.1, MAT.Wood, COL.MaderaOscura)
end
-- Caja de madera
local function caja(padre, cf, s)
	s = s or 1.8
	parte(padre, "Caja", V3(s, s, s), cf * CF(0, s / 2 - 0.05, 0), MAT.WoodPlanks, COL.MaderaClara)
	parte(padre, "Fleje", V3(s + 0.1, 0.2, s + 0.1), cf * CF(0, s * 0.2, 0), MAT.Wood, COL.MaderaOscura)
	parte(padre, "Fleje", V3(s + 0.1, 0.2, s + 0.1), cf * CF(0, s * 0.8, 0), MAT.Wood, COL.MaderaOscura)
end
-- Mata de hierba alta con briznas inclinadas
local function mataHierba(padre, x, z, escala)
	local s = escala or 1
	local colBase = varia(VERDES[rndI(1, #VERDES)], 10)
	local n = rndI(4, 6)
	for i = 1, n do
		local ang = (i / n) * 2 * PI + rnd(-0.3, 0.3)
		local alt = rnd(0.8, 1.45) * s
		local bx, bz = x + cos(ang) * 0.22 * s, z + sin(ang) * 0.22 * s
		if libre(bx, bz, 0.5) then
			local cf = CF(bx, alt * 0.45, bz) * CFrame.Angles(0, ang, rad(rnd(10, 24)))
			parte(padre, "Brizna", V3(0.14 * s, alt, 0.22 * s), cf, MAT.Grass, varia(colBase, 8),
				{ CanCollide = false, CastShadow = false })
		end
	end
end
-- Flor individual con formas distintas
local function flor(padre, x, z, tipoIdx, escala)
	local t = TIPOS_FLOR[tipoIdx] or TIPOS_FLOR[1]
	local s = escala or 1
	local alto = t.alto * s * rnd(0.85, 1.15)
	local inclinacion = CFrame.Angles(rnd(-0.12, 0.12), rnd(0, 2 * PI), rnd(-0.12, 0.12))
	local base = CF(x, 0, z) * inclinacion
	local col = varia(t.color, 10)

	parte(padre, "TalloFlor", V3(0.07 * s, alto, 0.07 * s), base * CF(0, alto / 2, 0),
		MAT.Grass, rgb(62, 124, 48), { CanCollide = false, CastShadow = false })

	local cabeza = base * CF(0, alto, 0)

	if t.forma == "disco" then
		local r = t.tam * s
		cilindroCF(padre, "Petalo", cabeza, r, 0.07, MAT.SmoothPlastic, col,
			{ CanCollide = false, CastShadow = false })
		if t.centro then
			esfera(padre, "CentroFlor", (cabeza * CF(0, 0.06, 0)).Position, r * 0.55, MAT.SmoothPlastic,
				t.centro, { CanCollide = false, CastShadow = false })
		end
	elseif t.forma == "espiga" then
		for i = 1, 4 do
			local d = t.tam * s * (1 - i * 0.1)
			esfera(padre, "Espiga", (base * CF(rnd(-0.05, 0.05) * s, alto + i * 0.14 * s, rnd(-0.05, 0.05) * s)).Position,
				d, MAT.SmoothPlastic, varia(col, 12), { CanCollide = false, CastShadow = false })
		end
	elseif t.forma == "campana" then
		for i = 1, 3 do
			local a = i * 2 * PI / 3
			esfera(padre, "Campana", (cabeza * CF(cos(a) * 0.12 * s, -0.1 * s, sin(a) * 0.12 * s)).Position,
				t.tam * s * 0.8, MAT.SmoothPlastic, varia(col, 10), { CanCollide = false, CastShadow = false })
		end
	elseif t.forma == "copa" then
		for i = 1, 3 do
			local a = i * 2 * PI / 3
			parte(padre, "PetaloCopa", V3(t.tam * s * 0.55, t.tam * s * 1.1, 0.08),
				cabeza * CFrame.Angles(0, a, rad(-16)) * CF(0, t.tam * s * 0.35, 0),
				MAT.SmoothPlastic, varia(col, 10), { CanCollide = false, CastShadow = false })
		end
	elseif t.forma == "racimo" then
		for i = 1, 4 do
			esfera(padre, "Florecilla", (cabeza * CF(rnd(-0.14, 0.14) * s, rnd(-0.08, 0.08) * s, rnd(-0.14, 0.14) * s)).Position,
				t.tam * s * 0.85, MAT.SmoothPlastic, varia(col, 10), { CanCollide = false, CastShadow = false })
		end
		if t.centro then
			esfera(padre, "CentroRacimo", cabeza.Position, t.tam * s * 0.45, MAT.SmoothPlastic, t.centro,
				{ CanCollide = false, CastShadow = false })
		end
	end
end
-- Parche de flores silvestres
local function parcheFlores(padre, x, z, cantidad, tipoBase)
	local n = cantidad or rndI(4, 7)
	tipoBase = tipoBase or rndI(1, #TIPOS_FLOR)
	local radio = rnd(1.6, 2.6)
	for _ = 1, n do
		local a = rnd(0, 2 * PI)
		local d = sqrt(rng:NextNumber()) * radio
		local tipo = (rng:NextNumber() < 0.72) and tipoBase or rndI(1, #TIPOS_FLOR)
		local fx, fz = x + cos(a) * d, z + sin(a) * d
		if libre(fx, fz, 1.0) then
			flor(padre, fx, fz, tipo, rnd(0.85, 1.2))
		end
	end
end
-- Farola de hierro con luz calida
local function farola(padre, x, z, y0)
	y0 = y0 or 0
	local m = Instance.new("Model")
	m.Name = "Farola"
	m.Parent = padre
	cilindro(m, "Base", V3(x, y0 + 0.35, z), 0.55, 0.9, MAT.Cobblestone, COL.RocaOscura)
	cilindro(m, "Poste", V3(x, y0 + 3.1, z), 0.2, 5.6, MAT.Metal, COL.Hierro)
	parte(m, "Plato", V3(1.5, 0.15, 1.5), V3(x, y0 + 5.95, z), MAT.Metal, COL.Hierro)
	for _, dx in ipairs({ -0.45, 0.45 }) do
		for _, dz in ipairs({ -0.45, 0.45 }) do
			parte(m, "BarraLinterna", V3(0.12, 1.3, 0.12), V3(x + dx, y0 + 6.65, z + dz), MAT.Metal, COL.Hierro)
		end
	end
	local nucleo = parte(m, "Cristal", V3(0.8, 1.1, 0.8), V3(x, y0 + 6.65, z), MAT.Neon, COL.LuzCalida, { Transparency = 0.15 })
	parte(m, "Tapa", V3(1.4, 0.18, 1.4), V3(x, y0 + 7.35, z), MAT.Metal, COL.Hierro)
	esfera(m, "Remate", V3(x, y0 + 7.65, z), 0.4, MAT.Metal, COL.Hierro)
	luz(nucleo, COL.LuzCalida, 1.5, 22)
end
-- Banco de madera y hierro (B en el suelo, -Z = frente)
local function banco(padre, B)
	for i = -1, 1 do
		parte(padre, "Asiento", V3(5.4, 0.22, 0.5), B * CF(0, 1.2, i * 0.55), MAT.WoodPlanks, COL.Madera)
	end
	for i = 0, 2 do
		parte(padre, "Respaldo", V3(5.4, 0.35, 0.15), B * CF(0, 1.65 + i * 0.42, 0.78), MAT.WoodPlanks, COL.Madera)
	end
	for _, sx in ipairs({ -2.4, 2.4 }) do
		parte(padre, "PataDel", V3(0.2, 1.1, 0.2), B * CF(sx, 0.6, -0.6), MAT.Metal, COL.Hierro)
		parte(padre, "PataTras", V3(0.2, 2.6, 0.2), B * CF(sx, 1.3, 0.95), MAT.Metal, COL.Hierro)
		parte(padre, "Larguero", V3(0.2, 0.2, 1.8), B * CF(sx, 1.0, 0.17), MAT.Metal, COL.Hierro)
		parte(padre, "Reposabrazos", V3(0.2, 0.2, 1.7), B * CF(sx, 1.75, 0.1), MAT.Metal, COL.Hierro)
		parte(padre, "SoporteBrazo", V3(0.2, 0.55, 0.2), B * CF(sx, 1.45, -0.7), MAT.Metal, COL.Hierro)
	end
end

-- Camino de losas irregulares con bordillos de piedra
local function camino(padre, a, b, ancho)
	local dir = b - a
	local largo = dir.Magnitude
	if largo < 0.1 then return end
	dir = dir.Unit
	local lado = V3(-dir.Z, 0, dir.X)
	local mid = (a + b) / 2
	local base = V3(mid.X, -0.09, mid.Z)
	parte(padre, "BaseCamino", V3(ancho, 0.3, largo), CFrame.lookAt(base, base + dir), MAT.Ground, COL.Tierra)

	local paso = 3.6
	local nF = math.max(1, floor(largo / paso))
	local pasoR = largo / nF
	local nC = math.max(1, floor(ancho / 2.8))
	local anchoC = ancho / nC
	for i = 0, nF - 1 do
		if i % 3 == 0 then
			local nB = math.min(3, nF - i)
			local tC = (i + nB * 0.5) * pasoR
			for _, s in ipairs({ -1, 1 }) do
				local bPos = a + dir * tC + lado * (s * (ancho * 0.5 + 0.38))
				local bCF = CFrame.lookAt(V3(bPos.X, 0.09, bPos.Z), V3(bPos.X + dir.X, 0.09, bPos.Z + dir.Z))
				parte(padre, "BordilloCamino", V3(0.9, 0.42, pasoR * nB - 0.12), bCF, MAT.Cobblestone, colPiedra())
			end
		end
		for j = 0, nC - 1 do
			local t = (i + 0.5) * pasoR + rnd(-0.12, 0.12)
			local off = (j + 0.5 - nC / 2) * anchoC + rnd(-0.12, 0.12)
			local top = rnd(0.11, 0.21)
			local c = a + dir * t + lado * off
			local pos = V3(c.X, top - 0.25, c.Z)
			local cf = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, rnd(-0.12, 0.12), 0)
			parte(padre, "Losa", V3(anchoC - 0.16 + rnd(-0.1, 0.05), 0.5, pasoR - 0.16 + rnd(-0.2, 0.1)), cf,
				rng:NextNumber() < 0.72 and MAT.Cobblestone or MAT.Slate, colPiedra())
		end
	end
end

-- ============================================================================
-- 2. TERRENO, MONTANAS Y RIO
-- ============================================================================
local function construirTerreno(raiz)
	local f = carpeta(raiz, "Terreno")

	-- Suelo 800x800 (tope Y = 0) partido por el cauce (X -14..14)
	parte(f, "PradoOeste", V3(386, 4, 800), V3(-207, -2, 0), MAT.Grass, COL.Hierba)
	parte(f, "PradoEste", V3(386, 4, 800), V3(207, -2, 0), MAT.Grass, COL.Hierba)

	pcall(function()
		Workspace.Terrain:Clear()
		Workspace.Terrain.Decoration = false
	end)

	local lim = carpeta(f, "LimitesInvisibles")
	for i, d in ipairs({
		{ V3(808, 300, 4), V3(0, 150, 402) }, { V3(808, 300, 4), V3(0, 150, -402) },
		{ V3(4, 300, 808), V3(402, 150, 0) }, { V3(4, 300, 808), V3(-402, 150, 0) },
	}) do
		parte(lim, "Limite" .. i, d[1], d[2], MAT.SmoothPlastic, Color3.new(1, 1, 1),
			{ Transparency = 1, CastShadow = false })
	end

	local montanas = carpeta(f, "Montanas")
	local function montana(cx, cz, base, alt, yaw)
		local m = Instance.new("Model")
		m.Name = "Montana"
		m.Parent = montanas

		local function construirPico(px, pz, pBase, pAlt, pYaw, conNieve)
			local tiers = rndI(5, 7)
			local y = -1.5
			for i = 1, tiers do
				local progreso = (i - 1) / (tiers - 1)
				local h = (pAlt / tiers) * rnd(0.85, 1.3)
				local k = (1 - progreso * 0.78) ^ 1.15
				local ancho = pBase * k * rnd(0.88, 1.08)
				local prof = pBase * k * rnd(0.84, 1.12)
				local desfaseX = rnd(-pBase * 0.04, pBase * 0.04)
				local desfaseZ = rnd(-pBase * 0.04, pBase * 0.04)
				local inclinacion = CFrame.Angles(rnd(-0.07, 0.07), pYaw + i * 0.35 + rnd(-0.2, 0.2), rnd(-0.07, 0.07))
				local cf = CF(px + desfaseX, y + h / 2, pz + desfaseZ) * inclinacion
				local g = rnd(88, 128)
				local matRoca = (i % 2 == 0) and MAT.Slate or MAT.Rock
				parte(m, "Roca" .. i, V3(ancho, h + 0.4, prof), cf, matRoca, rgb(g, g - 3, g - 7))

				if conNieve and i >= tiers - 1 and pAlt > 52 then
					parte(m, "Nieve" .. i, V3(ancho * 0.96, 0.9, prof * 0.96), cf * CF(0, h / 2 + 0.15, 0),
						MAT.Snow, rgb(242, 246, 252))
				elseif i <= 2 then
					parte(m, "FaldaHierba" .. i, V3(ancho * 1.03, 0.7, prof * 1.03), cf * CF(0, h / 2 + 0.05, 0),
						MAT.Grass, varia(COL.Hierba, 10))
				end
				y = y + h * 0.92
			end

			local puntaCF = CF(px, y + pAlt * 0.06, pz) * CFrame.Angles(0, pYaw, 0)
			local matPunta = (conNieve and pAlt > 52) and MAT.Snow or MAT.Rock
			local colPunta = (conNieve and pAlt > 52) and rgb(245, 248, 255) or COL.RocaClara
			parte(m, "Cresta", V3(pBase * 0.18, pAlt * 0.18, pBase * 0.18),
				puntaCF * CFrame.Angles(rad(18), rad(45), rad(15)), matPunta, colPunta)
		end

		construirPico(cx, cz, base, alt, yaw, true)

		for s = 1, 2 do
			local ang = yaw + (s == 1 and 1.1 or -1.2) + rnd(-0.25, 0.25)
			local dist = base * rnd(0.32, 0.44)
			construirPico(
				cx + cos(ang) * dist,
				cz + sin(ang) * dist,
				base * rnd(0.58, 0.72),
				alt * rnd(0.62, 0.82),
				ang,
				alt > 68
			)
		end

		for b = 1, 4 do
			local ang = yaw + b * (PI / 2) + rnd(-0.3, 0.3)
			local dist = base * 0.42
			local rTam = base * rnd(0.24, 0.34)
			parte(m, "Estribacion" .. b, V3(rTam, alt * 0.24, rTam * 0.8),
				CF(cx + cos(ang) * dist, alt * 0.08, cz + sin(ang) * dist) * CFrame.Angles(rad(12), ang, 0),
				MAT.Rock, varia(COL.RocaOscura, 12))
		end
	end

	for k = 0, 12 do
		local x = -350 + k * 58 + rnd(-8, 8)
		if math.abs(x) > 52 and math.abs(x + 90) > 82 then
			montana(x, 350 + rnd(-6, 6), rnd(78, 112), rnd(55, 92), rnd(0, PI))
			montana(x, -350 + rnd(-6, 6), rnd(78, 112), rnd(55, 92), rnd(0, PI))
		end
	end
	for k = 0, 10 do
		local z = -300 + k * 60 + rnd(-8, 8)
		if math.abs(z) > 72 then
			montana(-350 + rnd(-6, 6), z, rnd(78, 112), rnd(55, 92), rnd(0, PI))
		end
		if math.abs(z) > 130 then
			montana(350 + rnd(-6, 6), z, rnd(78, 112), rnd(55, 92), rnd(0, PI))
		end
	end

	for _, s in ipairs({ 1, -1 }) do
		parte(f, "Garganta" .. s, V3(110, 36, 14), V3(0, 16, s * 391), MAT.Slate, COL.RocaOscura)
		parte(f, "GargantaCima" .. s, V3(100, 22, 12), V3(0, 45, s * 391), MAT.Rock, COL.Roca)
	end
end

local function construirRio(raiz)
	local f = carpeta(raiz, "Rio")
	parte(f, "LechoArena", V3(27.9, 1, 800), V3(0, -3.5, 0), MAT.Sand, COL.Arena)
	parte(f, "Agua", V3(27.8, 2.35, 800), V3(0, -1.775, 0), MAT.Glass, COL.Agua,
		{ Transparency = 0.35, CanCollide = false, CastShadow = false })
	for i = 1, 45 do
		local d = rnd(1.2, 3.6)
		parte(f, "RocaLecho" .. i, V3(d, d * rnd(0.6, 1), d * rnd(0.8, 1.2)),
			CF(rnd(-12.5, 12.5), -3 + d * 0.25, rnd(-390, 390)) * CFrame.Angles(rnd(-0.3, 0.3), rnd(0, PI), rnd(-0.3, 0.3)),
			MAT.Rock, varia(COL.Roca, 14))
	end
	for i = 1, 40 do
		local d = rnd(1, 2.6)
		local z = rnd(-390, 390)
		if math.abs(z) > 12 then
			local s = (i % 2 == 0) and 1 or -1
			parte(f, "RocaOrilla" .. i, V3(d, d * 0.8, d * 1.1),
				CF(s * (14 + rnd(0.2, 1.6)), d * 0.25, z) * CFrame.Angles(0, rnd(0, PI), 0),
				MAT.Rock, varia(COL.Roca, 14))
		end
	end
	for i, p in ipairs({ { -1, 35 }, { 1, -35 }, { -1, -60 }, { 1, 60 } }) do
		parte(f, "EscalonRio" .. i, V3(3.2, 1.5, 6), V3(p[1] * 12.4, -2.25, p[2]), MAT.Cobblestone, COL.Roca)
	end
end

-- ============================================================================
-- 3. PLAZA CENTRAL, FUENTE, SPAWN Y BANCOS (lado oeste)
-- ============================================================================
local function construirPlaza(raiz)
	local f = carpeta(raiz, "Plaza")
	local cx, cz = PLAZA.x, PLAZA.z
	ocupar(cx, cz, 36)

	cilindro(f, "PlazaAdoquin", V3(cx, -0.12, cz), 26, 0.4, MAT.Cobblestone, COL.Adoquin)
	cilindro(f, "PlazaPizarra", V3(cx, -0.04, cz), 19.5, 0.4, MAT.Slate, COL.Pizarra)
	cilindro(f, "PlazaCentro", V3(cx, 0.04, cz), 14, 0.4, MAT.Cobblestone, COL.AdoquinClaro)
	for i = 0, 7 do
		local a = i * PI / 4
		local pos = V3(cx + cos(a) * 22.75, 0.04, cz + sin(a) * 22.75)
		parte(f, "Radio" .. i, V3(1.8, 0.2, 5.8), CFrame.lookAt(pos, V3(cx, 0.04, cz)), MAT.Slate, COL.PizarraOscura)
	end
	for i = 0, 35 do
		local a = (i / 36) * 2 * PI
		local salta = false
		for _, ar in ipairs({ 0, PI / 2, PI, 3 * PI / 2, 2 * PI }) do
			if math.abs(a - ar) < 0.2 then salta = true end
		end
		if not salta then
			local pos = V3(cx + cos(a) * 26.6, 0.1, cz + sin(a) * 26.6)
			parte(f, "Bordillo" .. i, V3(4.1, 0.4, 1.0), CFrame.lookAt(pos, V3(cx, 0.1, cz)), MAT.Cobblestone, colPiedra())
		end
	end

	local fu = carpeta(f, "Fuente")
	cilindro(fu, "Base", V3(cx, 0.15, cz), 8.4, 0.5, MAT.Slate, COL.PizarraOscura)
	anillo(fu, "MuroBajo", V3(cx, 0.9, cz), 7.7, 18, 1.0, 1.0, MAT.Cobblestone, COL.RocaClara)
	anillo(fu, "Remate", V3(cx, 1.525, cz), 7.7, 18, 0.25, 1.35, MAT.Slate, COL.Pizarra)
	cilindro(fu, "Agua1", V3(cx, 0.825, cz), 7.15, 0.75, MAT.Glass, COL.Agua, { Transparency = 0.3, CanCollide = false })
	cilindro(fu, "Columna1", V3(cx, 1.825, cz), 1.6, 2.75, MAT.Cobblestone, COL.RocaClara)
	cilindro(fu, "Plato2", V3(cx, 3.4, cz), 4.2, 0.4, MAT.Slate, COL.Pizarra)
	anillo(fu, "Muro2_", V3(cx, 3.9, cz), 3.9, 12, 0.7, 0.7, MAT.Cobblestone, COL.RocaClara)
	cilindro(fu, "Agua2", V3(cx, 3.8, cz), 3.5, 0.35, MAT.Neon, rgb(110, 190, 255), { Transparency = 0.4, CanCollide = false })
	cilindro(fu, "Columna2", V3(cx, 5.1, cz), 0.75, 3.0, MAT.Cobblestone, COL.RocaClara)
	cilindro(fu, "Plato3", V3(cx, 6.55, cz), 2.0, 0.3, MAT.Slate, COL.Pizarra)
	anillo(fu, "Muro3_", V3(cx, 6.95, cz), 1.8, 8, 0.5, 0.4, MAT.Cobblestone, COL.RocaClara)
	cilindro(fu, "Agua3", V3(cx, 6.85, cz), 1.45, 0.25, MAT.Neon, rgb(110, 190, 255), { Transparency = 0.4, CanCollide = false })
	local chorro = cilindro(fu, "Chorro", V3(cx, 7.85, cz), 0.2, 1.8, MAT.Neon, rgb(150, 220, 255),
		{ Transparency = 0.35, CanCollide = false })
	esfera(fu, "GotaSuperior", V3(cx, 8.8, cz), 0.9, MAT.Neon, rgb(170, 230, 255), { Transparency = 0.3, CanCollide = false })
	luz(chorro, rgb(150, 215, 255), 1.6, 18)
	local boq = parte(fu, "Boquilla", V3(0.4, 0.2, 0.4), V3(cx, 8.9, cz), MAT.SmoothPlastic, Color3.new(1, 1, 1),
		{ Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
	local pe = Instance.new("ParticleEmitter")
	pe.Rate = 45
	pe.Lifetime = NumberRange.new(0.8, 1.3)
	pe.Speed = NumberRange.new(3, 5)
	pe.SpreadAngle = Vector2.new(35, 35)
	pe.Acceleration = V3(0, -12, 0)
	pe.Size = NumberSequence.new(0.35, 0.1)
	pe.Transparency = NumberSequence.new(0.3, 1)
	pe.Color = ColorSequence.new(rgb(200, 235, 255))
	pe.LightEmission = 0.6
	pe.Parent = boq

	local sp = Instance.new("SpawnLocation")
	sp.Name = "SpawnPlaza"
	sp.Anchored = true
	sp.Size = V3(7, 0.3, 7)
	sp.Position = V3(cx + 13.5, 0.3, cz)
	sp.Material = MAT.Slate
	sp.Color = COL.PizarraOscura
	sp.TopSurface = Enum.SurfaceType.Smooth
	sp.Neutral = true
	sp.Duration = 0
	for _, c in ipairs(sp:GetChildren()) do
		if c:IsA("Decal") then c:Destroy() end
	end
	sp.Parent = f
	parte(f, "IncrustacionSpawn1", V3(4.6, 0.1, 0.5), V3(cx + 13.5, 0.47, cz), MAT.Metal, COL.Dorado)
	parte(f, "IncrustacionSpawn2", V3(0.5, 0.1, 4.6), V3(cx + 13.5, 0.47, cz), MAT.Metal, COL.Dorado, nil)

	local bancos = carpeta(f, "Bancos")
	for i = 0, 3 do
		local a = PI / 4 + i * PI / 2
		local pos = V3(cx + cos(a) * 16, 0.16, cz + sin(a) * 16)
		banco(bancos, CFrame.lookAt(pos, V3(cx, 0.16, cz)))
	end
end

-- ============================================================================
-- 4. PUENTE DE PIEDRA Y MADERA, ARQUEADO (X -22..22, Z = 0)
-- ============================================================================
local function hDeck(x)
	local t = x / 22
	return 0.1 + 2.6 * (1 - t * t)
end

local function construirPuente(raiz)
	local f = carpeta(raiz, "Puente")
	local N = 16
	local xs = {}
	for i = 0, N do xs[i] = -22 + 44 * i / N end

	local tablero = carpeta(f, "Tablero")
	local barandilla = carpeta(f, "Barandillas")
	for i = 0, N - 1 do
		local x1, x2 = xs[i], xs[i + 1]
		segmento(tablero, "Tabla" .. i, V3(x1, hDeck(x1) - 0.25, 0), V3(x2, hDeck(x2) - 0.25, 0), 10, 0.5,
			MAT.WoodPlanks, (i % 2 == 0) and COL.Madera or COL.MaderaClara)
		for _, s in ipairs({ 1, -1 }) do
			segmento(tablero, "BordilloPiedra", V3(x1, hDeck(x1) - 0.2, s * 5.7), V3(x2, hDeck(x2) - 0.2, s * 5.7),
				1.4, 0.7, MAT.Cobblestone, colPiedra())
			for _, al in ipairs({ 0.6, 1.25 }) do
				segmento(barandilla, "Pasamanos", V3(x1, hDeck(x1) + 0.15 + al, s * 5.7),
					V3(x2, hDeck(x2) + 0.15 + al, s * 5.7), 0.22, 0.22, MAT.Wood, COL.MaderaOscura)
			end
		end
	end
	for i = 0, N do
		for _, s in ipairs({ 1, -1 }) do
			local y0 = hDeck(xs[i]) + 0.15
			parte(barandilla, "Poste", V3(0.35, 1.7, 0.35), V3(xs[i], y0 + 0.85, s * 5.7), MAT.Wood, COL.MaderaOscura)
			parte(barandilla, "CapuchonPoste", V3(0.55, 0.18, 0.55), V3(xs[i], y0 + 1.77, s * 5.7), MAT.Cobblestone, COL.RocaClara)
		end
	end

	local arco = carpeta(f, "Arco")
	local a, b, cy, n = 10.5, 4.3, -2.5, 14
	local pts = {}
	for k = 0, n do
		local th = PI * k / n
		pts[k] = V3(a * cos(th), cy + b * sin(th), 0)
	end
	for k = 0, n - 1 do
		segmento(arco, "Dovela" .. k, pts[k], pts[k + 1], 12.2 + (k % 2) * 0.1, 0.9, MAT.Cobblestone, colPiedra(), nil, 0.12)
	end
	for _, xv in ipairs({ 2.6, 5.2, 7.8 }) do
		for _, s in ipairs({ 1, -1 }) do
			local x = s * xv
			local base = cy + b * sqrt(1 - (xv / a) ^ 2) + 0.3
			local top = hDeck(xv) - 0.3
			parte(arco, "Columnilla", V3(1.2, top - base, 12.5), V3(x, (top + base) / 2, 0), MAT.Cobblestone, colPiedra())
		end
	end
	local pilares = carpeta(f, "Pilares")
	local xb = { 10.3, 12.7, 15.1, 17.5, 19.9, 22.1 }
	for i = 1, #xb - 1 do
		local xm = (xb[i] + xb[i + 1]) / 2
		local top = hDeck(xm) - 0.3
		for _, s in ipairs({ 1, -1 }) do
			parte(pilares, "Estribo", V3(xb[i + 1] - xb[i], top + 3.2, 12.6 + (i % 2) * 0.1),
				V3(s * xm, (top - 3.2) / 2, 0), MAT.Cobblestone, colPiedra())
		end
	end
	for _, s in ipairs({ 1, -1 }) do
		parte(f, "Acceso", V3(4, 0.3, 12.6), V3(s * 24, -0.05, 0), MAT.Cobblestone, COL.Adoquin)
		for _, sz in ipairs({ 1, -1 }) do
			local px, pz = s * 23.5, sz * 7.1
			parte(f, "PilarAntorcha", V3(1.4, 3.6, 1.4), V3(px, 1.6, pz), MAT.Cobblestone, COL.RocaClara)
			parte(f, "BraseroPilar", V3(1.0, 0.3, 1.0), V3(px, 3.55, pz), MAT.Metal, COL.Hierro)
			local brasa = esfera(f, "LlamaPilar", V3(px, 4.0, pz), 0.7, MAT.Neon, COL.Fuego, { CanCollide = false, Transparency = 0.2 })
			fuego(brasa, 4, 7)
			luz(brasa, rgb(255, 160, 70), 2, 22)
		end
	end
end

-- ============================================================================
-- 4b. PUENTES SECUNDARIOS SOBRE EL RIO (Z = +-110)
-- ============================================================================
local function construirPuentesSecundarios(raiz)
	local f = carpeta(raiz, "PuentesSecundarios")
	for _, z in ipairs({ 110, -110 }) do
		local m = Instance.new("Model")
		m.Name = "PuenteZ" .. z
		m.Parent = f
		local N = 16
		local xs = {}
		for i = 0, N do xs[i] = -22 + 44 * i / N end

		for i = 0, N - 1 do
			segmento(m, "Tabla" .. i, V3(xs[i], 0.15, z), V3(xs[i + 1], 0.15, z), 10, 0.4,
				MAT.WoodPlanks, (i % 2 == 0) and COL.Madera or COL.MaderaClara)
		end

		for _, s in ipairs({ -1, 1 }) do
			segmento(m, "BordilloPiedra", V3(-22, 0.45, z + s * 5.2), V3(22, 0.45, z + s * 5.2),
				1.3, 0.6, MAT.Cobblestone, COL.RocaClara)
			segmento(m, "Pasamanos", V3(-22, 2.05, z + s * 5.2), V3(22, 2.05, z + s * 5.2),
				0.25, 0.25, MAT.Wood, COL.MaderaOscura)
			for i = 0, N do
				parte(m, "Poste", V3(0.32, 1.7, 0.32), V3(xs[i], 1.2, z + s * 5.2), MAT.Wood, COL.MaderaOscura)
				parte(m, "Capuchon", V3(0.5, 0.16, 0.5), V3(xs[i], 2.1, z + s * 5.2), MAT.Cobblestone, COL.RocaClara)
			end
		end

		for _, x in ipairs({ -12, 0, 12 }) do
			parte(m, "Pilona", V3(2.6, 4.2, 11), V3(x, -1.55, z), MAT.Cobblestone, colPiedra())
		end
		for _, tramo in ipairs({ { -12, 0 }, { 0, 12 } }) do
			local k = 8
			for i = 0, k - 1 do
				local x1 = tramo[1] + (tramo[2] - tramo[1]) * i / k
				local x2 = tramo[1] + (tramo[2] - tramo[1]) * (i + 1) / k
				local y1 = -2.4 + 1.2 * sin(PI * i / k)
				local y2 = -2.4 + 1.2 * sin(PI * (i + 1) / k)
				segmento(m, "Dovela", V3(x1, y1, z), V3(x2, y2, z), 10.8, 0.7,
					MAT.Cobblestone, colPiedra(), nil, 0.1)
			end
		end

		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local px, pz = sx * 23.5, z + sz * 6.6
				parte(m, "PilarAntorcha", V3(1.4, 3.6, 1.4), V3(px, 1.6, pz), MAT.Cobblestone, COL.RocaClara)
				parte(m, "BraseroPilar", V3(1.0, 0.3, 1.0), V3(px, 3.55, pz), MAT.Metal, COL.Hierro)
				local brasa = esfera(m, "LlamaPilar", V3(px, 4.0, pz), 0.7, MAT.Neon, COL.Fuego,
					{ CanCollide = false, Transparency = 0.2 })
				fuego(brasa, 4, 7)
				luz(brasa, rgb(255, 160, 70), 2, 22)
			end
		end
	end
end

-- ============================================================================
-- 5. CAMINOS PRINCIPALES, BRAZOS DE MANZANA Y FAROLAS
-- ============================================================================
local function construirCaminos(raiz)
	local f = carpeta(raiz, "Caminos")

	for _, s in ipairs(SEGMENTOS_CAMINO) do
		camino(f, V3(s.ax, 0, s.az), V3(s.bx, 0, s.bz), s.ancho)
	end

	local farolas = carpeta(f, "Farolas")
	local puestos = {
		{ x = -380, z = -7.6 }, { x = -320, z = 7.6 }, { x = -260, z = -7.6 },
		{ x = -200, z = 7.6 }, { x = -140, z = -7.6 },
		{ x = -45, z = 7.6 }, { x = 40, z = -7.6 }, { x = 100, z = 7.6 }, { x = 160, z = -7.6 },
		{ x = 220, z = 7.6 }, { x = 280, z = -7.6 }, { x = 340, z = 7.6 }, { x = 390, z = -7.6 },
		{ x = -82.4, z = 40 }, { x = -97.6, z = 100 }, { x = -82.4, z = 160 }, { x = -97.6, z = 220 },
		{ x = -82.4, z = 280 }, { x = -97.6, z = 340 }, { x = -82.4, z = 390 },
		{ x = -97.6, z = -40 }, { x = -82.4, z = -100 }, { x = -97.6, z = -160 }, { x = -82.4, z = -220 },
		{ x = -97.6, z = -280 }, { x = -82.4, z = -340 }, { x = -97.6, z = -390 },
		{ x = -250, z = 116.2 }, { x = -170, z = 103.8 }, { x = -90, z = 116.2 },
		{ x = 70, z = 103.8 }, { x = 150, z = 116.2 }, { x = 230, z = 103.8 },
		{ x = -250, z = -103.8 }, { x = -170, z = -116.2 }, { x = -90, z = -103.8 },
		{ x = 70, z = -116.2 }, { x = 150, z = -103.8 }, { x = 230, z = -116.2 },
		{ x = -176.2, z = -200 }, { x = -163.8, z = -120 }, { x = -176.2, z = 120 }, { x = -163.8, z = 200 },
		{ x = -266.2, z = -160 }, { x = -253.8, z = 160 },
		{ x = 136.2, z = -160 }, { x = 123.8, z = 160 },
		{ x = 246.2, z = -160 }, { x = 233.8, z = 160 },
	}
	local function fueraDeLosas(x, z)
		for _ = 1, 8 do
			for _, s in ipairs(SEGMENTOS_CAMINO) do
				local dxs, dzs = s.bx - s.ax, s.bz - s.az
				local len2 = dxs * dxs + dzs * dzs
				local t = len2 > 0 and math.clamp(((x - s.ax) * dxs + (z - s.az) * dzs) / len2, 0, 1) or 0
				local px, pz = s.ax + dxs * t, s.az + dzs * t
				local ex, ez = x - px, z - pz
				local d = sqrt(ex * ex + ez * ez)
				local margen = s.ancho * 0.5 + 0.8
				if d < margen then
					if d < 0.001 then
						local ux, uz
						if math.abs(dxs) < math.abs(dzs) then
							ux, uz = ((x >= s.ax) and 1 or -1), 0
						else
							ux, uz = 0, ((z >= s.az) and 1 or -1)
						end
						x, z = x + ux * margen, z + uz * margen
					else
						local emp = margen - d
						x, z = x + (ex / d) * emp, z + (ez / d) * emp
					end
				end
			end
		end
		return x, z
	end
	local aceptadas = {}
	for _, p in ipairs(puestos) do
		local x, z = fueraDeLosas(p.x, p.z)
		local separada = true
		for _, q in ipairs(aceptadas) do
			local dx, dz = x - q.x, z - q.z
			if dx * dx + dz * dz < 50 * 50 then
				separada = false
				break
			end
		end
		if separada then
			table.insert(aceptadas, { x = x, z = z })
			farola(farolas, x, z, 0)
		end
	end
end

-- ============================================================================
-- 6. UTILIDADES DE ARBOLES, ARBUSTOS Y ENEMIGOS (CON BILLBOARD DE VIDA)
-- ============================================================================
local function agregarBillboardVida(adornee, nombreMostrar, maxSalud, offsetY)
	local bb = Instance.new("BillboardGui")
	bb.Name = "BarraVida"
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(136, 42)
	bb.StudsOffset = V3(0, offsetY or 3.5, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = 75
	bb.Parent = adornee

	local fondo = Instance.new("Frame")
	fondo.Name = "Fondo"
	fondo.Size = UDim2.fromScale(1, 1)
	fondo.BackgroundColor3 = rgb(20, 20, 26)
	fondo.BackgroundTransparency = 0.25
	fondo.BorderSizePixel = 0
	fondo.Parent = bb
	local c1 = Instance.new("UICorner")
	c1.CornerRadius = UDim.new(0, 6)
	c1.Parent = fondo

	local lblNombre = Instance.new("TextLabel")
	lblNombre.Name = "Nombre"
	lblNombre.BackgroundTransparency = 1
	lblNombre.Position = UDim2.fromOffset(6, 2)
	lblNombre.Size = UDim2.new(1, -12, 0, 18)
	lblNombre.Font = Enum.Font.GothamBold
	lblNombre.Text = nombreMostrar
	lblNombre.TextColor3 = rgb(246, 242, 232)
	lblNombre.TextScaled = true
	lblNombre.Parent = fondo

	local barraBg = Instance.new("Frame")
	barraBg.Name = "BarraFondo"
	barraBg.Position = UDim2.fromOffset(6, 23)
	barraBg.Size = UDim2.new(1, -12, 0, 12)
	barraBg.BackgroundColor3 = rgb(52, 34, 34)
	barraBg.BorderSizePixel = 0
	barraBg.Parent = fondo
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(0, 4)
	c2.Parent = barraBg

	local relleno = Instance.new("Frame")
	relleno.Name = "Relleno"
	relleno.Size = UDim2.fromScale(1, 1)
	relleno.BackgroundColor3 = rgb(88, 212, 92)
	relleno.BorderSizePixel = 0
	relleno.Parent = barraBg
	local c3 = Instance.new("UICorner")
	c3.CornerRadius = UDim.new(0, 4)
	c3.Parent = relleno

	local lblHp = Instance.new("TextLabel")
	lblHp.Name = "TextoVida"
	lblHp.BackgroundTransparency = 1
	lblHp.Size = UDim2.fromScale(1, 1)
	lblHp.Font = Enum.Font.GothamBold
	lblHp.Text = string.format("%d / %d", maxSalud, maxSalud)
	lblHp.TextColor3 = rgb(255, 255, 255)
	lblHp.TextScaled = true
	lblHp.TextStrokeTransparency = 0.4
	lblHp.Parent = barraBg
end

local function crearBaseEnemigo(padre, nombreModelo, nombreMostrar, x, z, yaw, hrpTam, hrpY, maxSalud, offsetVida)
	local m = Instance.new("Model")
	m.Name = nombreModelo
	m.Parent = padre

	local cfBase = CF(x, hrpY, z) * CFrame.Angles(0, yaw, 0)
	local hrp = parte(m, "HumanoidRootPart", hrpTam, cfBase, MAT.SmoothPlastic, rgb(120, 120, 120),
		{ Transparency = 1, CanCollide = true })
	m.PrimaryPart = hrp

	local hum = Instance.new("Humanoid")
	hum.MaxHealth = maxSalud
	hum.Health = maxSalud
	hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	hum.Parent = m

	agregarBillboardVida(hrp, nombreMostrar, maxSalud, offsetVida)
	ocupar(x, z, 3.0)
	return m, hrp, cfBase
end

-- Enemigo: Arana (ZonaTela)
local function crearArana(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Arana", "Araña", x, z, yaw, V3(3.4, 2.0, 4.4), 1.0, 80, 2.6)
	local colCuerpo = rgb(34, 30, 42)
	local colAbdomen = rgb(48, 34, 58)
	local colPata = rgb(26, 24, 32)

	local torax = parte(m, "Torax", V3(1.8, 1.1, 1.8), base * CF(0, 0.15, -0.4), MAT.SmoothPlastic, colCuerpo)
	local abdomen = esfera(m, "Abdomen", (base * CF(0, 0.45, 1.25)).Position, 2.3, MAT.SmoothPlastic, colAbdomen)
	local cabeza = parte(m, "Head", V3(1.2, 0.9, 1.1), base * CF(0, 0.1, -1.55), MAT.SmoothPlastic, colCuerpo)
	soldar(hrp, torax)
	soldar(hrp, abdomen)
	soldar(hrp, cabeza)

	-- Ojos rojos brillantes
	for _, sx in ipairs({ -0.32, -0.12, 0.12, 0.32 }) do
		local ojo = esfera(m, "Ojo", (base * CF(sx, 0.25, -2.08)).Position, 0.2, MAT.Neon, rgb(235, 45, 45), { CanCollide = false })
		soldar(hrp, ojo)
	end

	-- 8 patas articuladas apoyadas en Y = 0 (local Y = -1.0)
	local zPatas = { -0.95, -0.35, 0.25, 0.85 }
	for _, lado in ipairs({ -1, 1 }) do
		for i, zp in ipairs(zPatas) do
			local p0 = (base * CF(lado * 0.8, 0.15, zp)).Position
			local p1 = (base * CF(lado * 1.9, 0.75, zp + (i - 2.5) * 0.22)).Position
			local p2 = (base * CF(lado * 2.45, -0.95, zp + (i - 2.5) * 0.45)).Position
			local f1 = segmento(m, "Femur", p0, p1, 0.22, 0.22, MAT.SmoothPlastic, colPata)
			local f2 = segmento(m, "Tibia", p1, p2, 0.18, 0.18, MAT.SmoothPlastic, colPata)
			soldar(hrp, f1)
			soldar(hrp, f2)
		end
	end
	return m
end

-- Enemigo: Golem (ZonaCuarzo)
local function crearGolem(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Golem", "Gólem de Cuarzo", x, z, yaw, V3(4.2, 6.4, 3.0), 3.2, 220, 4.8)
	local colPiedraG = rgb(104, 102, 112)
	local colOscuraG = rgb(76, 74, 84)

	-- Piernas apoyadas en Y = 0 (local Y = -3.2)
	for _, sx in ipairs({ -1.05, 1.05 }) do
		local pierna = parte(m, "Pierna", V3(1.3, 2.7, 1.4), base * CF(sx, -1.85, 0), MAT.Rock, colOscuraG)
		local pie = parte(m, "Pie", V3(1.45, 0.55, 1.75), base * CF(sx, -2.92, -0.15), MAT.Slate, colPiedraG)
		soldar(hrp, pierna)
		soldar(hrp, pie)
	end

	-- Torso macizo y hombreras
	local torso = parte(m, "Torso", V3(3.6, 2.8, 2.2), base * CF(0, 0.8, 0), MAT.Rock, colPiedraG)
	local nucleo = parte(m, "NucleoCuarzo", V3(1.1, 1.1, 0.4), base * CF(0, 0.85, -1.05) * CFrame.Angles(0, 0, rad(45)),
		MAT.Neon, COL.CuarzoBrillo)
	local cabeza = parte(m, "Head", V3(1.7, 1.4, 1.6), base * CF(0, 2.75, -0.15), MAT.Rock, colOscuraG)
	soldar(hrp, torso)
	soldar(hrp, nucleo)
	soldar(hrp, cabeza)

	-- Cristales de cuarzo incrustados en el hombro
	local cr1 = parte(m, "CristalHombro1", V3(0.55, 1.5, 0.55), base * CF(1.6, 2.35, 0.1) * CFrame.Angles(rad(14), 0, rad(-22)),
		MAT.Neon, COL.Cuarzo)
	local cr2 = parte(m, "CristalHombro2", V3(0.4, 1.05, 0.4), base * CF(-1.55, 2.15, 0.2) * CFrame.Angles(rad(-10), 0, rad(24)),
		MAT.Neon, COL.Cuarzo)
	soldar(hrp, cr1)
	soldar(hrp, cr2)

	-- Ojos brillantes
	for _, sx in ipairs({ -0.38, 0.38 }) do
		local ojo = parte(m, "Ojo", V3(0.28, 0.18, 0.12), base * CF(sx, 2.85, -0.96), MAT.Neon, COL.CuarzoBrillo, { CanCollide = false })
		soldar(hrp, ojo)
	end

	-- Brazos largos de piedra
	for _, sx in ipairs({ -2.4, 2.4 }) do
		local hombro = parte(m, "Hombro", V3(1.3, 1.3, 1.4), base * CF(sx * 0.9, 1.65, 0), MAT.Slate, colOscuraG)
		local brazo = parte(m, "Brazo", V3(1.15, 3.1, 1.2), base * CF(sx, 0.0, -0.15) * CFrame.Angles(rad(8), 0, 0), MAT.Rock, colPiedraG)
		soldar(hrp, hombro)
		soldar(hrp, brazo)
	end
	return m
end

-- Enemigo: Guardian de Savia (ZonaSavia)
local function crearGuardianSavia(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "GuardianSavia", "Guardián de Savia", x, z, yaw, V3(3.0, 5.2, 2.4), 2.6, 130, 4.1)
	local colCorteza = rgb(86, 58, 36)
	local colMusgo = rgb(62, 108, 48)

	-- Piernas/raices apoyadas en Y = 0 (local Y = -2.6)
	for _, sx in ipairs({ -0.75, 0.75 }) do
		local pierna = parte(m, "Pierna", V3(0.85, 2.2, 0.95), base * CF(sx, -1.5, 0), MAT.Wood, colCorteza)
		local raizPie = parte(m, "RaizPie", V3(1.1, 0.45, 1.35), base * CF(sx, -2.38, -0.15), MAT.Wood, COL.MaderaOscura)
		soldar(hrp, pierna)
		soldar(hrp, raizPie)
	end

	local torso = parte(m, "Torso", V3(2.3, 2.3, 1.5), base * CF(0, 0.65, 0), MAT.Wood, colCorteza)
	local veta = parte(m, "VetaSavia", V3(0.75, 1.45, 0.22), base * CF(0, 0.65, -0.72), MAT.Neon, COL.SaviaBrillo)
	local corona = esfera(m, "CopaMusgo", (base * CF(0, 2.75, 0.1)).Position, 2.2, MAT.Grass, colMusgo)
	local cabeza = parte(m, "Head", V3(1.3, 1.25, 1.25), base * CF(0, 2.15, -0.1), MAT.Wood, colCorteza)
	soldar(hrp, torso)
	soldar(hrp, veta)
	soldar(hrp, corona)
	soldar(hrp, cabeza)

	for _, sx in ipairs({ -0.32, 0.32 }) do
		local ojo = esfera(m, "Ojo", (base * CF(sx, 2.25, -0.72)).Position, 0.24, MAT.Neon, COL.SaviaBrillo, { CanCollide = false })
		soldar(hrp, ojo)
	end

	for _, sx in ipairs({ -1.55, 1.55 }) do
		local brazo = parte(m, "Brazo", V3(0.7, 2.45, 0.75), base * CF(sx, 0.45, -0.1) * CFrame.Angles(rad(10), 0, rad(sx > 0 and -8 or 8)),
			MAT.Wood, colCorteza)
		local gota = esfera(m, "GotaMano", (base * CF(sx * 1.05, -0.75, -0.25)).Position, 0.42, MAT.Neon, COL.Savia)
		soldar(hrp, brazo)
		soldar(hrp, gota)
	end
	return m
end

-- Enemigo: Lobo (ZonaBosque)
local function crearLobo(padre, x, z, yaw)
	local m, hrp, base = crearBaseEnemigo(padre, "Lobo", "Lobo", x, z, yaw, V3(2.0, 2.6, 4.2), 1.3, 100, 2.8)
	local colPelo = varia(rgb(112, 108, 104), 10)
	local colOscuro = rgb(68, 64, 62)

	local torso = parte(m, "Torso", V3(1.5, 1.25, 2.7), base * CF(0, 0.35, 0.1), MAT.SmoothPlastic, colPelo)
	local cuello = parte(m, "Cuello", V3(1.25, 1.1, 0.9), base * CF(0, 0.65, -1.25) * CFrame.Angles(rad(-18), 0, 0), MAT.SmoothPlastic, colOscuro)
	local cabeza = parte(m, "Head", V3(1.15, 0.95, 1.15), base * CF(0, 0.85, -1.9), MAT.SmoothPlastic, colPelo)
	local hocico = parte(m, "Hocico", V3(0.65, 0.55, 0.85), base * CF(0, 0.65, -2.65), MAT.SmoothPlastic, colOscuro)
	local cola = parte(m, "Cola", V3(0.38, 0.38, 1.35), base * CF(0, 0.5, 1.85) * CFrame.Angles(rad(22), 0, 0), MAT.SmoothPlastic, colOscuro)
	soldar(hrp, torso)
	soldar(hrp, cuello)
	soldar(hrp, cabeza)
	soldar(hrp, hocico)
	soldar(hrp, cola)

	for _, sx in ipairs({ -0.36, 0.36 }) do
		local oreja = parte(m, "Oreja", V3(0.28, 0.5, 0.25), base * CF(sx, 1.48, -1.75), MAT.SmoothPlastic, colOscuro)
		local ojo = parte(m, "Ojo", V3(0.18, 0.14, 0.1), base * CF(sx * 0.85, 0.95, -2.48), MAT.Neon, rgb(245, 210, 65), { CanCollide = false })
		soldar(hrp, oreja)
		soldar(hrp, ojo)
	end

	-- 4 patas apoyadas en Y = 0 (local Y = -1.3)
	for _, sx in ipairs({ -0.52, 0.52 }) do
		for _, sz in ipairs({ -0.95, 1.05 }) do
			local pata = parte(m, "Pata", V3(0.38, 1.35, 0.42), base * CF(sx, -0.625, sz), MAT.SmoothPlastic, colOscuro)
			soldar(hrp, pata)
		end
	end
	return m
end

-- Arbol variado (roble o pino) con opciones opcionales de telaranas o savia colgante
local function construirArbol(padre, x, z, estilo, escala, opciones)
	opciones = opciones or {}
	local s = escala or 1
	local m = Instance.new("Model")
	m.Name = opciones.nombre or "Arbol"
	m.Parent = padre

	local colTronco = opciones.colTronco or varia(COL.MaderaOscura, 8)
	local colHojas = opciones.colHojas or varia(HOJAS[rndI(1, #HOJAS)], 10)
	local altoTronco = (estilo == "pino" and 9.5 or 8.5) * s
	local radioTronco = (estilo == "pino" and 0.75 or 0.95) * s

	-- Tronco clavado en Y = -0.5 para no flotar nunca
	cilindro(m, "Tronco", V3(x, altoTronco * 0.5 - 0.5, z), radioTronco, altoTronco + 1.0, MAT.Wood, colTronco)
	-- Raices en la base
	for i = 1, 3 do
		local a = i * (2 * PI / 3) + rnd(-0.25, 0.25)
		parte(m, "Raiz" .. i, V3(0.55 * s, 0.9 * s, 1.6 * s),
			CF(x + cos(a) * radioTronco * 1.1, 0.25 * s, z + sin(a) * radioTronco * 1.1) * CFrame.Angles(rad(18), -a + PI / 2, 0),
			MAT.Wood, colTronco)
	end

	local yCopa = altoTronco - 0.4 * s
	local radioCopa = 4.6 * s
	if estilo == "pino" then
		for nivel = 1, 4 do
			local d = (7.4 - nivel * 1.35) * s
			local yn = (altoTronco * 0.55) + nivel * 2.1 * s
			cilindro(m, "CopaPino" .. nivel, V3(x, yn, z), d * 0.5, 2.3 * s, MAT.Grass, varia(colHojas, 8))
		end
		esfera(m, "PuntaPino", V3(x, altoTronco * 0.55 + 9.6 * s, z), 2.0 * s, MAT.Grass, varia(colHojas, 8))
	else
		esfera(m, "CopaCentro", V3(x, yCopa + 1.8 * s, z), 7.2 * s, MAT.Grass, colHojas)
		for i = 1, 4 do
			local a = (i / 4) * 2 * PI + rnd(-0.2, 0.2)
			esfera(m, "CopaLado" .. i, V3(x + cos(a) * 2.4 * s, yCopa + rnd(0.5, 1.8) * s, z + sin(a) * 2.4 * s),
				rnd(4.6, 5.8) * s, MAT.Grass, varia(colHojas, 10))
		end
	end

	-- Telaranas colgantes o enredadas SOLO si el arbol esta marcado con opciones.conTela
	if opciones.conTela then
		m:SetAttribute("TieneTela", true)
		for i = 1, 3 do
			local a = (i / 3) * 2 * PI + rnd(-0.3, 0.3)
			local pCopa = V3(x + cos(a) * (radioCopa * 0.62), yCopa - 0.3 * s, z + sin(a) * (radioCopa * 0.62))
			local pTronco = V3(x + cos(a) * (radioTronco * 0.9), yCopa * 0.48, z + sin(a) * (radioTronco * 0.9))
			segmento(m, "HiloTela" .. i, pCopa, pTronco, 0.16, 0.16, MAT.Fabric, COL.Tela, { Transparency = 0.2, CanCollide = false })
			-- Velo de telarana colgando directamente bajo la copa
			parte(m, "TelaranaColgante" .. i, V3(1.6 * s, 2.2 * s, 0.12),
				CF(pCopa.X, pCopa.Y - 1.1 * s, pCopa.Z) * CFrame.Angles(0, -a, 0),
				MAT.Fabric, COL.TelaSeda, { Transparency = 0.3, CanCollide = false })
		end
	end

	-- Savia colgante SOLO si el arbol esta marcado con opciones.conSavia
	if opciones.conSavia then
		m:SetAttribute("TieneSavia", true)
		for i = 1, 4 do
			local a = (i / 4) * 2 * PI + rnd(-0.25, 0.25)
			local rx = x + cos(a) * (radioCopa * 0.52)
			local rz = z + sin(a) * (radioCopa * 0.52)
			local largoHilo = rnd(1.5, 2.6) * s
			local yInicio = yCopa - 0.1 * s
			-- Hilo de savia unido a la copa y gota en la punta
			cilindro(m, "SaviaColgante" .. i, V3(rx, yInicio - largoHilo * 0.5, rz), 0.12 * s, largoHilo,
				MAT.Neon, COL.Savia, { Transparency = 0.15, CanCollide = false })
			esfera(m, "GotaSavia" .. i, V3(rx, yInicio - largoHilo, rz), 0.42 * s,
				MAT.Neon, COL.SaviaBrillo, { Transparency = 0.1, CanCollide = false })
		end
		-- Grifo de madera y cubo recolector apoyado en el suelo junto al tronco
		local angCubo = rnd(0, 2 * PI)
		local cx = x + cos(angCubo) * (radioTronco + 0.95)
		local cz = z + sin(angCubo) * (radioTronco + 0.95)
		local cubo = Instance.new("Model")
		cubo.Name = "NodoSavia"
		cubo:SetAttribute("TipoRecurso", "Savia")
		cubo.Parent = m
		cilindro(cubo, "CuboMadera", V3(cx, 0.65, cz), 0.72, 1.3, MAT.WoodPlanks, COL.Madera)
		cilindro(cubo, "SaviaCubo", V3(cx, 1.18, cz), 0.62, 0.22, MAT.Neon, COL.SaviaBrillo)
		segmento(cubo, "Espita", V3(x + cos(angCubo) * radioTronco, 2.0, z + sin(angCubo) * radioTronco),
			V3(cx, 1.75, cz), 0.2, 0.2, MAT.Wood, COL.MaderaOscura)
		cilindro(cubo, "ChorroSavia", V3(cx, 1.48, cz), 0.08, 0.6, MAT.Neon, COL.Savia, { CanCollide = false })
	end

	ocupar(x, z, 3.8 * s)
	return m
end

local function construirArbusto(padre, x, z, escala)
	local s = escala or 1
	local col = varia(HOJAS[rndI(1, #HOJAS)], 12)
	local m = Instance.new("Model")
	m.Name = "Arbusto"
	m.Parent = padre
	esfera(m, "Copa1", V3(x, 0.95 * s, z), 2.4 * s, MAT.Grass, col)
	esfera(m, "Copa2", V3(x + 0.8 * s, 0.75 * s, z + 0.45 * s), 1.8 * s, MAT.Grass, varia(col, 10))
	esfera(m, "Copa3", V3(x - 0.7 * s, 0.7 * s, z - 0.4 * s), 1.7 * s, MAT.Grass, varia(col, 10))
	ocupar(x, z, 1.9 * s)
	return m
end

-- ============================================================================
-- 7. ZONA DE TELA (PradoOeste: X = -246..-184, Z = 18..94)
-- ============================================================================
local function construirZonaTela(raiz)
	local f = carpeta(raiz, "ZonaTela")
	local fArboles = carpeta(f, "Arboles")
	local fNodos = carpeta(f, "NodosTela")
	local fEnemigos = carpeta(f, "Enemigos")

	-- 10 arboles en el prado oeste despejado: SOLO 4 tienen telaranas colgantes/enredadas
	local arbolesTela = {
		{ x = -240, z = 28,  escala = 1.05, conTela = true  },
		{ x = -222, z = 24,  escala = 0.95, conTela = false },
		{ x = -196, z = 30,  escala = 1.10, conTela = true  },
		{ x = -242, z = 56,  escala = 1.00, conTela = false },
		{ x = -216, z = 54,  escala = 1.15, conTela = true  },
		{ x = -190, z = 58,  escala = 0.95, conTela = false },
		{ x = -238, z = 84,  escala = 1.05, conTela = false },
		{ x = -212, z = 86,  escala = 1.00, conTela = true  },
		{ x = -188, z = 84,  escala = 0.92, conTela = false },
		{ x = -202, z = 44,  escala = 0.90, conTela = false },
	}
	for i, a in ipairs(arbolesTela) do
		if libre(a.x, a.z, 3.5) then
			construirArbol(fArboles, a.x, a.z, (i % 3 == 0) and "pino" or "roble", a.escala, {
				nombre = a.conTela and ("ArbolConTela_" .. i) or ("Arbol_" .. i),
				conTela = a.conTela,
			})
		end
	end

	-- 6 puntos/nodos de tela anclados sobre el suelo
	local nodos = {
		{ x = -230, z = 40 }, { x = -206, z = 34 }, { x = -228, z = 68 },
		{ x = -202, z = 68 }, { x = -224, z = 80 }, { x = -194, z = 72 },
	}
	for i, n in ipairs(nodos) do
		if libre(n.x, n.z, 2.5) then
			local m = Instance.new("Model")
			m.Name = "NodoTela_" .. i
			m:SetAttribute("TipoRecurso", "Tela")
			m.Parent = fNodos
			local yaw = rnd(0, PI)
			local base = CF(n.x, 0, n.z) * CFrame.Angles(0, yaw, 0)
			-- Dos estacas clavadas y lienzo/telarana tensada entre ellas
			cilindroCF(m, "Estaca1", base * CF(-1.3, 1.35, 0), 0.16, 3.1, MAT.Wood, COL.MaderaOscura)
			cilindroCF(m, "Estaca2", base * CF(1.3, 1.35, 0), 0.16, 3.1, MAT.Wood, COL.MaderaOscura)
			parte(m, "Travesano", V3(2.9, 0.2, 0.2), base * CF(0, 2.55, 0), MAT.Wood, COL.Madera)
			parte(m, "MantoTela", V3(2.3, 1.9, 0.14), base * CF(0, 1.5, 0), MAT.Fabric, COL.Tela, { Transparency = 0.15 })
			esfera(m, "CapulloSeda", (base * CF(0, 0.45, 0.35)).Position, 1.05, MAT.Fabric, COL.TelaSeda)
			ocupar(n.x, n.z, 2.6)
		end
	end

	-- 4 enemigos Arana bien apoyados en el suelo
	local aranas = {
		{ x = -232, z = 50, yaw = rad(35) },
		{ x = -208, z = 48, yaw = rad(-60) },
		{ x = -220, z = 74, yaw = rad(140) },
		{ x = -196, z = 78, yaw = rad(-125) },
	}
	for _, e in ipairs(aranas) do
		if libre(e.x, e.z, 2.2) then
			crearArana(fEnemigos, e.x, e.z, e.yaw)
		end
	end
end

-- ============================================================================
-- 8. ZONA DE CUARZO (PradoEste: X = 146..224, Z = 18..94)
-- ============================================================================
local function construirZonaCuarzo(raiz)
	local f = carpeta(raiz, "ZonaCuarzo")
	local fFormaciones = carpeta(f, "Formaciones")
	local fEnemigos = carpeta(f, "Enemigos")

	-- 12 formaciones rocosas: SOLO 5 tienen cristales de cuarzo (alternando rocas sin cuarzo)
	local formaciones = {
		{ x = 154, z = 26, escala = 1.15, conCuarzo = true  },
		{ x = 178, z = 24, escala = 1.00, conCuarzo = false },
		{ x = 204, z = 28, escala = 1.20, conCuarzo = false },
		{ x = 218, z = 42, escala = 1.10, conCuarzo = true  },
		{ x = 156, z = 54, escala = 1.05, conCuarzo = false },
		{ x = 184, z = 52, escala = 1.35, conCuarzo = true  },
		{ x = 208, z = 58, escala = 0.95, conCuarzo = false },
		{ x = 152, z = 82, escala = 1.15, conCuarzo = true  },
		{ x = 176, z = 84, escala = 1.00, conCuarzo = false },
		{ x = 202, z = 82, escala = 1.25, conCuarzo = true  },
		{ x = 218, z = 74, escala = 0.90, conCuarzo = false },
		{ x = 168, z = 40, escala = 0.90, conCuarzo = false },
	}

	for i, r in ipairs(formaciones) do
		if libre(r.x, r.z, 4.0) then
			local m = Instance.new("Model")
			m.Name = r.conCuarzo and ("VetaCuarzo_" .. i) or ("Roca_" .. i)
			if r.conCuarzo then m:SetAttribute("TipoRecurso", "Cuarzo") end
			m.Parent = fFormaciones

			local s = r.escala
			local yaw = rnd(0, 2 * PI)
			local base = CF(r.x, 0, r.z) * CFrame.Angles(0, yaw, 0)
			-- Roca principal y dos rocas laterales bien asentadas en el suelo
			parte(m, "RocaBase", V3(4.6 * s, 3.2 * s, 4.2 * s), base * CF(0, 1.2 * s, 0) * CFrame.Angles(rad(4), 0, rad(-5)),
				MAT.Rock, varia(COL.Roca, 12))
			parte(m, "RocaLado1", V3(3.0 * s, 2.2 * s, 2.8 * s), base * CF(2.1 * s, 0.85 * s, 0.9 * s) * CFrame.Angles(0, rad(28), rad(8)),
				MAT.Slate, varia(COL.RocaOscura, 10))
			parte(m, "RocaLado2", V3(2.6 * s, 1.9 * s, 2.5 * s), base * CF(-1.9 * s, 0.7 * s, -0.8 * s) * CFrame.Angles(rad(-6), rad(-22), 0),
				MAT.Rock, varia(COL.RocaClara, 10))

			-- Cristales de cuarzo SOLO en las vetas seleccionadas
			if r.conCuarzo then
				for k = 1, 5 do
					local ang = (k / 5) * 2 * PI + rnd(-0.2, 0.2)
					local altoC = rnd(2.2, 3.8) * s
					local anchoC = rnd(0.55, 0.95) * s
					local off = V3(cos(ang) * 1.1 * s, 2.1 * s + altoC * 0.25, sin(ang) * 1.1 * s)
					local cfC = base * CF(off) * CFrame.Angles(rad(rnd(-20, 20)), ang, rad(rnd(-20, 20)))
					local cr = parte(m, "CristalCuarzo" .. k, V3(anchoC, altoC, anchoC), cfC,
						(k % 2 == 0) and MAT.Neon or MAT.Glass, (k % 2 == 0) and COL.CuarzoBrillo or COL.Cuarzo,
						{ Transparency = (k % 2 == 0) and 0.1 or 0.2 })
					if k == 1 then
						luz(cr, COL.CuarzoBrillo, 0.9, 14)
					end
				end
			end
			ocupar(r.x, r.z, 4.4 * s)
		end
	end

	-- 3 enemigos Golem apoyados en el suelo
	local golems = {
		{ x = 168, z = 66, yaw = rad(-30) },
		{ x = 196, z = 40, yaw = rad(115) },
		{ x = 190, z = 70, yaw = rad(-145) },
	}
	for _, g in ipairs(golems) do
		if libre(g.x, g.z, 3.0) then
			crearGolem(fEnemigos, g.x, g.z, g.yaw)
		end
	end
end

-- ============================================================================
-- 9. ZONA DE SAVIA (PradoEste Sur: X = 36..114, Z = -94..-18)
-- ============================================================================
local function construirZonaSavia(raiz)
	local f = carpeta(raiz, "ZonaSavia")
	local fArboles = carpeta(f, "Arboles")
	local fEnemigos = carpeta(f, "Enemigos")

	-- 11 arboles: SOLO 5 seleccionados tienen savia colgante y cubo recolector
	local arbolesSavia = {
		{ x = 44,  z = -28, escala = 1.10, conSavia = true  },
		{ x = 68,  z = -24, escala = 0.95, conSavia = false },
		{ x = 96,  z = -30, escala = 1.15, conSavia = true  },
		{ x = 108, z = -52, escala = 1.00, conSavia = false },
		{ x = 42,  z = -58, escala = 1.05, conSavia = false },
		{ x = 74,  z = -54, escala = 1.20, conSavia = true  },
		{ x = 94,  z = -66, escala = 0.95, conSavia = false },
		{ x = 46,  z = -84, escala = 1.10, conSavia = true  },
		{ x = 72,  z = -86, escala = 1.00, conSavia = false },
		{ x = 102, z = -84, escala = 1.15, conSavia = true  },
		{ x = 58,  z = -42, escala = 0.92, conSavia = false },
	}
	for i, a in ipairs(arbolesSavia) do
		if libre(a.x, a.z, 4.0) then
			construirArbol(fArboles, a.x, a.z, "roble", a.escala, {
				nombre = a.conSavia and ("ArbolSavia_" .. i) or ("Arbol_" .. i),
				conSavia = a.conSavia,
				colHojas = a.conSavia and rgb(86, 128, 44) or nil,
			})
		end
	end

	-- 4 enemigos Guardianes de Savia asignados a la zona
	local guardianes = {
		{ x = 58, z = -66, yaw = rad(20) },
		{ x = 84, z = -40, yaw = rad(-80) },
		{ x = 86, z = -76, yaw = rad(150) },
		{ x = 62, z = -76, yaw = rad(-45) },
	}
	for _, g in ipairs(guardianes) do
		if libre(g.x, g.z, 2.6) then
			crearGuardianSavia(fEnemigos, g.x, g.z, g.yaw)
		end
	end
end

-- ============================================================================
-- 10. ZONA DE BOSQUE (PradoEste Norte: X = 36..114, Z = 18..94)
-- ============================================================================
local function construirZonaBosque(raiz)
	local f = carpeta(raiz, "ZonaBosque")
	local fArboles = carpeta(f, "Arboles")
	local fArbustos = carpeta(f, "Arbustos")
	local fEnemigos = carpeta(f, "Enemigos")

	-- Agrupacion densa de arboles variados (roble y pino) sin pisar caminos ni el rio
	local arbolesBosque = {
		{ 40, 24, "pino", 1.15 }, { 54, 22, "roble", 1.05 }, { 70, 24, "pino", 1.20 },
		{ 88, 22, "roble", 1.00 }, { 106, 26, "pino", 1.10 }, { 42, 42, "roble", 1.15 },
		{ 58, 38, "pino", 1.00 }, { 76, 40, "roble", 1.20 }, { 94, 38, "pino", 1.15 },
		{ 110, 44, "roble", 1.05 }, { 40, 60, "pino", 1.10 }, { 54, 56, "roble", 0.95 },
		{ 72, 58, "pino", 1.25 }, { 90, 56, "roble", 1.10 }, { 108, 62, "pino", 1.05 },
		{ 42, 78, "roble", 1.05 }, { 58, 76, "pino", 1.15 }, { 74, 78, "roble", 1.10 },
		{ 92, 74, "pino", 1.05 }, { 108, 82, "roble", 1.15 }, { 50, 90, "pino", 1.00 },
		{ 84, 90, "roble", 1.05 },
	}
	for i, a in ipairs(arbolesBosque) do
		if libre(a[1], a[2], 3.5) then
			construirArbol(fArboles, a[1], a[2], a[3], a[4], { nombre = "ArbolBosque_" .. i })
		end
	end

	-- 18 arbustos repartidos por el sotobosque
	for _ = 1, 18 do
		for _ = 1, 10 do
			local bx, bz = rnd(38, 112), rnd(20, 92)
			if libre(bx, bz, 2.0) then
				construirArbusto(fArbustos, bx, bz, rnd(0.85, 1.3))
				break
			end
		end
	end

	-- 5 enemigos Lobo bien apoyados sobre el suelo
	local lobos = {
		{ x = 48, z = 32, yaw = rad(40) },
		{ x = 82, z = 30, yaw = rad(-70) },
		{ x = 64, z = 48, yaw = rad(110) },
		{ x = 98, z = 66, yaw = rad(-140) },
		{ x = 66, z = 84, yaw = rad(15) },
	}
	for _, l in ipairs(lobos) do
		if libre(l.x, l.z, 2.2) then
			crearLobo(fEnemigos, l.x, l.z, l.yaw)
		end
	end
end

-- ============================================================================
-- 11. FLORES SILVESTRES Y HIERBA ALTA
-- ============================================================================
local function construirVegetacion(raiz)
	local f = carpeta(raiz, "Vegetacion")

	local function hierbaBaja(padre, x, z)
		local s = rnd(0.6, 1.1)
		local col = varia(VERDES[rndI(1, #VERDES)], 12)
		local cf = CF(x, 0.28 * s, z) * CFrame.Angles(0, rnd(0, 2 * PI), rad(rnd(8, 22)))
		parte(padre, "HierbaBaja", V3(0.1 * s, 0.55 * s, 0.16 * s), cf, MAT.Grass, col,
			{ CanCollide = false, CastShadow = false })
	end

	for _ = 1, 360 do
		local x, z = rnd(-290, 290), rnd(-290, 290)
		if libre(x, z, 3.0) then
			parcheFlores(f, x, z, rndI(4, 7))
		end
	end

	for _ = 1, 900 do
		local x, z = rnd(-290, 290), rnd(-290, 290)
		if libre(x, z, 2.2) then
			mataHierba(f, x, z, rnd(0.85, 1.35))
		end
	end

	for _ = 1, 180 do
		local x, z = rnd(-290, 290), rnd(-290, 290)
		if libre(x, z, 2.0) then
			flor(f, x, z, rndI(1, #TIPOS_FLOR), rnd(0.9, 1.15))
		end
	end

	for _ = 1, 5200 do
		local x, z = rnd(-290, 290), rnd(-290, 290)
		if libre(x, z, 1.6) then
			hierbaBaja(f, x, z)
		end
	end

	-- Barrido final: cualquier pieza que rozara el pavimento se elimina
	for _, d in ipairs(f:GetDescendants()) do
		if d:IsA("BasePart") then
			local x, z = d.Position.X, d.Position.Z
			local dxp, dzp = x - PLAZA.x, z - PLAZA.z
			local sobrePavimento = (dxp * dxp + dzp * dzp < 31 * 31)
				or (math.abs(x) < 29 and math.abs(z) < 10)
				or (math.abs(x) < 29 and math.abs(math.abs(z) - 110) < 10)
			if not sobrePavimento then
				for _, s in ipairs(SEGMENTOS_CAMINO) do
					if distSeg(x, z, s.ax, s.az, s.bx, s.bz) < s.ancho * 0.5 + 0.8 then
						sobrePavimento = true
						break
					end
				end
			end
			if sobrePavimento then d:Destroy() end
		end
	end
end

-- EJECUCION: construir todo el mapa
local raiz = Instance.new("Folder")
raiz.Name = "MapaMedieval"
raiz.Parent = Workspace
construirTerreno(raiz)
construirRio(raiz)
construirPlaza(raiz)
construirPuente(raiz)
construirPuentesSecundarios(raiz)
construirCaminos(raiz)
construirZonaTela(raiz)
construirZonaCuarzo(raiz)
construirZonaSavia(raiz)
construirZonaBosque(raiz)
construirVegetacion(raiz)
print("Mapa medieval v8 construido en Workspace.MapaMedieval (con ZonaTela, ZonaCuarzo, ZonaSavia y ZonaBosque)")
```

