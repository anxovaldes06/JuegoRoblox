--!strict
-- HunterQuestService (ServerScriptService.HunterQuestService)
-- Sistema centralizado de Misiones del Cazador por tipo de enemigo:
--   Opciones separadas: "Lobo", "Golem", "Araña", "Bandido"
--   Flujo por enemigo: Aceptar (5) -> Completar y Entregar -> Matar 15 -> Entregar -> Matar 30 -> Entregar

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HunterQuestService = {}

export type EstadoContrato = "Disponible" | "EnCurso" | "ListaParaEntregar" | "Completada"

export type DatosCadena = {
	estado: EstadoContrato,
	fase: number,        -- 1 (5 bajas), 2 (15 bajas), 3 (30 bajas)
	progreso: number,    -- Bajas acumuladas en la fase actual
	objetivo: number,    -- Meta de la fase actual (5, 15 o 30)
	completada: boolean, -- true al entregar la Fase 3
}

export type RecompensaFase = {
	oro: number,
	xp: number,
}

HunterQuestService.ENEMIGOS = { "Lobo", "Golem", "Araña", "Bandido" }
HunterQuestService.METAS_FASE = { 5, 15, 30 }

local PLURALES: { [string]: string } = {
	Lobo = "Lobos",
	Golem = "Golems",
	["Araña"] = "Arañas",
	Bandido = "Bandidos",
}

local ICONOS_NPC: { [string]: { texto: string, color: Color3, idMenu: string } } = {
	Lobo = { texto = "LOBOS", color = Color3.fromRGB(92, 86, 78), idMenu = "Caza_Lobo" },
	Golem = { texto = "GOLEMS", color = Color3.fromRGB(72, 108, 126), idMenu = "Caza_Golem" },
	["Araña"] = { texto = "ARAÑAS", color = Color3.fromRGB(84, 58, 102), idMenu = "Caza_Arana" },
	Bandido = { texto = "BANDIDOS", color = Color3.fromRGB(132, 62, 52), idMenu = "Caza_Bandido" },
}

HunterQuestService.RECOMPENSAS = {
	Lobo = {
		{ oro = 60, xp = 80 },
		{ oro = 180, xp = 240 },
		{ oro = 420, xp = 550 },
	},
	Golem = {
		{ oro = 120, xp = 150 },
		{ oro = 350, xp = 450 },
		{ oro = 800, xp = 1000 },
	},
	["Araña"] = {
		{ oro = 50, xp = 70 },
		{ oro = 150, xp = 210 },
		{ oro = 360, xp = 480 },
	},
	Bandido = {
		{ oro = 75, xp = 100 },
		{ oro = 220, xp = 300 },
		{ oro = 500, xp = 700 },
	},
} :: { [string]: { RecompensaFase } }

-- Hook público para conectar con SistemaEconomia / EstadisticasJugador
HunterQuestService.OnEntregarRecompensa = nil :: ((player: Player, tipoEnemigo: string, fase: number, recompensa: RecompensaFase) -> ())?

local progresoJugadores: { [Player]: { [string]: DatosCadena } } = {}
local ultimoTeleportPlaza: { [Player]: number } = {}

local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "Remotes"
	remotesFolder.Parent = ReplicatedStorage
end

local function asegurarRemoteEvent(nombre: string): RemoteEvent
	local ev = remotesFolder:FindFirstChild(nombre)
	if ev and ev:IsA("RemoteEvent") then
		return ev
	end
	local nuevo = Instance.new("RemoteEvent")
	nuevo.Name = nombre
	nuevo.Parent = remotesFolder
	return nuevo
end

local function asegurarRemoteFunction(nombre: string): RemoteFunction
	local rf = remotesFolder:FindFirstChild(nombre)
	if rf and rf:IsA("RemoteFunction") then
		return rf
	end
	local nuevo = Instance.new("RemoteFunction")
	nuevo.Name = nombre
	nuevo.Parent = remotesFolder
	return nuevo
end

local SincronizarCaza = asegurarRemoteEvent("SincronizarCaza")
local ObtenerEstadoCaza = asegurarRemoteFunction("ObtenerEstadoCaza")
local VolverAPlaza = asegurarRemoteEvent("VolverAPlaza")

local function normalizarEnemigo(tipo: string): string?
	local limpio = string.lower(tipo)
	if string.find(limpio, "golem", 1, true) then
		return "Golem"
	elseif string.find(limpio, "lobo", 1, true) then
		return "Lobo"
	elseif string.find(limpio, "arana", 1, true) or string.find(limpio, "araña", 1, true) then
		return "Araña"
	elseif string.find(limpio, "bandido", 1, true) then
		return "Bandido"
	end
	return nil
end

local function crearEstadoInicial(): { [string]: DatosCadena }
	local estado: { [string]: DatosCadena } = {}
	for _, enemigo in ipairs(HunterQuestService.ENEMIGOS) do
		estado[enemigo] = {
			estado = "Disponible",
			fase = 1,
			progreso = 0,
			objetivo = HunterQuestService.METAS_FASE[1],
			completada = false,
		}
	end
	return estado
end

function HunterQuestService:ObtenerProgreso(player: Player): { [string]: DatosCadena }
	if not progresoJugadores[player] then
		progresoJugadores[player] = crearEstadoInicial()
	end
	return progresoJugadores[player]
end

local function notificarCliente(player: Player, extra: { [string]: any }?)
	local payload: { [string]: any } = {
		estado = HunterQuestService:ObtenerProgreso(player),
	}
	if extra then
		for k, v in pairs(extra) do
			payload[k] = v
		end
	end
	SincronizarCaza:FireClient(player, payload)
end

-- ============================================================================
-- ACEPTAR CONTRATO INDIVIDUAL (Lobos, Golems, Arañas o Bandidos)
-- ============================================================================
function HunterQuestService:AceptarContrato(player: Player, tipoEnemigo: string): boolean
	local enemigo = normalizarEnemigo(tipoEnemigo)
	if not enemigo then
		return false
	end
	local estadoJugador = self:ObtenerProgreso(player)
	local cadena = estadoJugador[enemigo]
	if not cadena or cadena.completada or cadena.estado ~= "Disponible" then
		return false
	end

	cadena.estado = "EnCurso"
	cadena.progreso = 0
	cadena.objetivo = HunterQuestService.METAS_FASE[cadena.fase] or 5

	notificarCliente(player, { ultimoEnemigo = enemigo })
	return true
end

-- ============================================================================
-- ENTREGAR CONTRATO COMPLETADO (5 -> pasa a 15, 15 -> pasa a 30, 30 -> Maestría)
-- ============================================================================
function HunterQuestService:EntregarContrato(player: Player, tipoEnemigo: string): boolean
	local enemigo = normalizarEnemigo(tipoEnemigo)
	if not enemigo then
		return false
	end
	local estadoJugador = self:ObtenerProgreso(player)
	local cadena = estadoJugador[enemigo]
	if not cadena or cadena.estado ~= "ListaParaEntregar" then
		return false
	end

	local faseEntregada = cadena.fase
	local tablaRec = HunterQuestService.RECOMPENSAS[enemigo]
	local recompensa: RecompensaFase = if tablaRec and tablaRec[faseEntregada]
		then tablaRec[faseEntregada]
		else { oro = 50, xp = 50 }

	if HunterQuestService.OnEntregarRecompensa then
		task.spawn(HunterQuestService.OnEntregarRecompensa, player, enemigo, faseEntregada, recompensa)
	else
		local stats = player:FindFirstChild("leaderstats")
		local xpVal = stats and stats:FindFirstChild("XP")
		if xpVal and xpVal:IsA("IntValue") then
			xpVal.Value += recompensa.xp
		end
		local perfil = player:FindFirstChild("Perfil")
		local oroVal = perfil and perfil:FindFirstChild("Oro")
		if oroVal and oroVal:IsA("IntValue") then
			oroVal.Value += recompensa.oro
		end
	end

	-- Siguiente misión: 5 -> 15 -> 30 -> Completada
	if cadena.fase < #HunterQuestService.METAS_FASE then
		cadena.fase += 1
		cadena.progreso = 0
		cadena.objetivo = HunterQuestService.METAS_FASE[cadena.fase]
		cadena.estado = "EnCurso"
	else
		cadena.progreso = cadena.objetivo
		cadena.completada = true
		cadena.estado = "Completada"
	end

	notificarCliente(player, {
		ultimoEnemigo = enemigo,
		faseEntregada = faseEntregada,
		recompensa = recompensa,
	})
	return true
end

-- ============================================================================
-- REGISTRAR BAJAS EN COMBATE (solo suma si el contrato está "EnCurso")
-- ============================================================================
function HunterQuestService:RegistrarBaja(player: Player, tipoEnemigo: string)
	if not player or not player:IsDescendantOf(Players) then
		return
	end

	local enemigo = normalizarEnemigo(tipoEnemigo)
	if not enemigo then
		return
	end

	local estadoJugador = self:ObtenerProgreso(player)
	local cadena = estadoJugador[enemigo]
	if not cadena or cadena.estado ~= "EnCurso" then
		return
	end

	cadena.progreso = math.min(cadena.objetivo, cadena.progreso + 1)
	local listaParaEntregar = false

	if cadena.progreso >= cadena.objetivo then
		cadena.estado = "ListaParaEntregar"
		listaParaEntregar = true
	end

	notificarCliente(player, {
		ultimoEnemigo = enemigo,
		listaParaEntregar = listaParaEntregar,
	})
end

-- ============================================================================
-- INTEGRACIÓN CON EL MENÚ DEL CAZADOR (4 tarjetas: Lobos, Golems, Arañas, Bandidos)
-- ============================================================================
function HunterQuestService:ObtenerOpcionesMenu(player: Player): { { [string]: any } }
	local estadoJugador = self:ObtenerProgreso(player)
	local opciones: { { [string]: any } } = {}

	for _, enemigo in ipairs(HunterQuestService.ENEMIGOS) do
		local cadena = estadoJugador[enemigo]
		local plural = PLURALES[enemigo] or enemigo
		local metaInfo = ICONOS_NPC[enemigo]
		local tablaRec = HunterQuestService.RECOMPENSAS[enemigo]
		local rec = if tablaRec and tablaRec[cadena.fase] then tablaRec[cadena.fase] else { oro = 50, xp = 50 }

		local estadoTexto = "DISPONIBLE"
		local textoBoton = string.format("ACEPTAR (%d)", cadena.objetivo)
		local habilitado = true

		if cadena.estado == "EnCurso" then
			estadoTexto = string.format("EN CURSO (%d/%d)", cadena.progreso, cadena.objetivo)
			textoBoton = string.format("%d / %d", cadena.progreso, cadena.objetivo)
			habilitado = false
		elseif cadena.estado == "ListaParaEntregar" then
			estadoTexto = string.format("¡LISTA! (%d/%d)", cadena.progreso, cadena.objetivo)
			textoBoton = "ENTREGAR"
			habilitado = true
		elseif cadena.estado == "Completada" then
			estadoTexto = "COMPLETADA (3/3)"
			textoBoton = "MAESTRÍA"
			habilitado = false
		end

		local subtituloFase = if cadena.completada
			then "Todas las cacerías de " .. string.lower(plural) .. " completadas."
			else string.format("Misión %d/3: Mata %d %s (%d/%d)", cadena.fase, cadena.objetivo, string.lower(plural), cadena.progreso, cadena.objetivo)

		table.insert(opciones, {
			id = metaInfo.idMenu,
			nombre = "Caza de " .. plural,
			descripcion = subtituloFase,
			detalleTexto = string.format("Recompensa: +%d Oro, +%d XP  |  %s", rec.oro, rec.xp, estadoTexto),
			textoBoton = textoBoton,
			habilitado = habilitado,
			iconoTexto = metaInfo.texto,
			colorPreview = metaInfo.color,
		})
	end

	return opciones
end

function HunterQuestService:ProcesarAccionCazador(player: Player, itemId: string): boolean
	local enemigo = normalizarEnemigo(itemId)
	if not enemigo then
		return false
	end
	local cadena = self:ObtenerProgreso(player)[enemigo]
	if not cadena then
		return false
	end
	if cadena.estado == "Disponible" then
		return self:AceptarContrato(player, enemigo)
	elseif cadena.estado == "ListaParaEntregar" then
		return self:EntregarContrato(player, enemigo)
	end
	return false
end

function HunterQuestService:Iniciar()
	Players.PlayerAdded:Connect(function(player: Player)
		progresoJugadores[player] = crearEstadoInicial()
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		progresoJugadores[player] = nil
		ultimoTeleportPlaza[player] = nil
	end)

	for _, p in ipairs(Players:GetPlayers()) do
		if not progresoJugadores[p] then
			progresoJugadores[p] = crearEstadoInicial()
		end
	end

	ObtenerEstadoCaza.OnServerInvoke = function(player: Player)
		return self:ObtenerProgreso(player)
	end

	VolverAPlaza.OnServerEvent:Connect(function(player: Player)
		local ahora = os.clock()
		if ultimoTeleportPlaza[player] and (ahora - ultimoTeleportPlaza[player]) < 4 then
			return
		end
		ultimoTeleportPlaza[player] = ahora

		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			local spawnLoc = Workspace:FindFirstChildOfClass("SpawnLocation")
			local destino = if spawnLoc then (spawnLoc.CFrame + Vector3.new(0, 4, 0)) else CFrame.new(0, 6, 0)
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = destino
		end
	end)
end

return HunterQuestService