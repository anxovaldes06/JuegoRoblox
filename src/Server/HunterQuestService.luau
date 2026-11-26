--!strict
-- HunterQuestService (ServerScriptService.HunterQuestService)
-- Sistema centralizado de Misiones del Cazador por tipo de enemigo:
--   Enemigos independientes: "Golem", "Lobo", "Araña", "Bandido"
--   Fases secuenciales por enemigo: Fase 1 (5 bajas) -> Fase 2 (15 bajas) -> Fase 3 (30 bajas)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HunterQuestService = {}

export type DatosCadena = {
	fase: number,        -- 1, 2, 3 o 4 (4 = todas las fases completadas)
	progreso: number,    -- Bajas acumuladas en la fase actual
	objetivo: number,    -- Meta de la fase actual (5, 15 o 30)
	completada: boolean, -- true al terminar la Fase 3
}

export type RecompensaFase = {
	oro: number,
	xp: number,
}

-- Configuración de fases y recompensas base por enemigo
HunterQuestService.ENEMIGOS = { "Golem", "Lobo", "Araña", "Bandido" }
HunterQuestService.METAS_FASE = { 5, 15, 30 }

HunterQuestService.RECOMPENSAS = {
	Golem = {
		{ oro = 120, xp = 150 },
		{ oro = 350, xp = 450 },
		{ oro = 800, xp = 1000 },
	},
	Lobo = {
		{ oro = 60, xp = 80 },
		{ oro = 180, xp = 240 },
		{ oro = 420, xp = 550 },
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

-- Hook público para conectar con tu núcleo de datos (SistemaEconomia / EstadisticasJugador)
HunterQuestService.OnEntregarRecompensa = nil :: ((player: Player, tipoEnemigo: string, fase: number, recompensa: RecompensaFase) -> ())?

local progresoJugadores: { [Player]: { [string]: DatosCadena } } = {}
local ultimoTeleportPlaza: { [Player]: number } = {}

-- Asegura que existan los Remotes necesarios en ReplicatedStorage.Remotes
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
local AceptarMision = asegurarRemoteEvent("AceptarMision")

-- Normaliza nombres como "Arana" (usado en ConfigEnemigos.luau) -> "Araña"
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

-- ============================================================================
-- FUNCIÓN PRINCIPAL PARA REGISTRAR BAJAS DESDE TU SISTEMA DE COMBATE
-- ============================================================================
function HunterQuestService:RegistrarBaja(player: Player, tipoEnemigo: string)
	if not player or not player:IsDescendantOf(Players) then
		return
	end

	local enemigoNormalizado = normalizarEnemigo(tipoEnemigo)
	if not enemigoNormalizado then
		return -- Ignora otros enemigos no incluidos en las 4 cadenas (ej. Goblin)
	end

	local estadoJugador = self:ObtenerProgreso(player)
	local cadena: DatosCadena = estadoJugador[enemigoNormalizado]
	if not cadena or cadena.completada then
		return
	end

	cadena.progreso += 1
	local faseCompletada: number? = nil
	local recompensaOtorgada: RecompensaFase? = nil

	if cadena.progreso >= cadena.objetivo then
		faseCompletada = cadena.fase
		local tablaRec = HunterQuestService.RECOMPENSAS[enemigoNormalizado]
		recompensaOtorgada = if tablaRec then tablaRec[cadena.fase] else { oro = 50, xp = 50 }

		-- Entregar recompensa mediante el hook conectado o respaldo en leaderstats
		if HunterQuestService.OnEntregarRecompensa and recompensaOtorgada then
			task.spawn(HunterQuestService.OnEntregarRecompensa, player, enemigoNormalizado, cadena.fase, recompensaOtorgada)
		elseif recompensaOtorgada then
			-- Respaldo automático si existe leaderstats (XP / Oro)
			local stats = player:FindFirstChild("leaderstats")
			local xpVal = stats and stats:FindFirstChild("XP")
			if xpVal and xpVal:IsA("IntValue") then
				xpVal.Value += recompensaOtorgada.xp
			end
		end

		-- Desbloquear siguiente fase (1 -> 2 -> 3 -> Completada)
		if cadena.fase < 3 then
			cadena.fase += 1
			cadena.progreso = 0
			cadena.objetivo = HunterQuestService.METAS_FASE[cadena.fase]
		else
			cadena.progreso = cadena.objetivo
			cadena.completada = true
		end
	end

	-- Notificar al cliente para actualizar el HUD en tiempo real
	SincronizarCaza:FireClient(player, {
		estado = estadoJugador,
		ultimoEnemigo = enemigoNormalizado,
		faseCompletada = faseCompletada,
		recompensa = recompensaOtorgada,
	})
end

function HunterQuestService:Iniciar()
	Players.PlayerAdded:Connect(function(player: Player)
		progresoJugadores[player] = crearEstadoInicial()
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		progresoJugadores[player] = nil
		ultimoTeleportPlaza[player] = nil
	end)

	AceptarMision.OnServerEvent:Connect(function(player: Player, tipo: any)
		if tipo == "Cazador" then
			player:SetAttribute("MisionesCazadorActivas", true)
			SincronizarCaza:FireClient(player, {
				estado = self:ObtenerProgreso(player),
				activa = true,
			})
		end
	end)

	for _, p in ipairs(Players:GetPlayers()) do
		if not progresoJugadores[p] then
			progresoJugadores[p] = crearEstadoInicial()
		end
	end

	ObtenerEstadoCaza.OnServerInvoke = function(player: Player)
		return self:ObtenerProgreso(player)
	end

	-- Manejo seguro del botón de emergencia "Volver a la plaza"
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