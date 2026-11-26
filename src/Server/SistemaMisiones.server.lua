--!strict
-- Misiones del Mercader (Tela, Cuarzo y Savia) y del Cazador (enemigos + contratos por fases).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local HunterQuestService = require(ServerScriptService:WaitForChild("HunterQuestService"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local function asegurarRemote(nombre: string): RemoteEvent
	local existente = Remotes:FindFirstChild(nombre)
	if existente and existente:IsA("RemoteEvent") then
		return existente
	end
	local nuevo = Instance.new("RemoteEvent")
	nuevo.Name = nombre
	nuevo.Parent = Remotes
	return nuevo
end

local AceptarMision = asegurarRemote("AceptarMision")
local EntregarMision = asegurarRemote("EntregarMision")
local ProgresoActualizado = asegurarRemote("ProgresoActualizado")

local META_INICIAL = 5
local META_MAXIMA = 50
local PASO_META = 5

local function recompensaMercader(meta: number): (number, number)
	return 60 + meta * 12, 40 + meta * 8
end

local function recompensaCazador(meta: number): (number, number)
	return 50 + meta * 10, 35 + meta * 7
end

local npcMercader = Workspace:FindFirstChild("NPC_Mercader")
local npcCazador = Workspace:FindFirstChild("NPC_Cazador")

type EstadoMision = { estado: string, progreso: number }
type EstadoJugador = { mercader: EstadoMision, cazador: EstadoMision, ultima: string }
local estados: { [Player]: EstadoJugador } = {}

local function estadoDe(player: Player): EstadoJugador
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

local function sincronizarAtributosMision(player: Player)
	local e = estadoDe(player)
	player:SetAttribute("MisionRecursosActiva", e.mercader.estado == "activa")
	player:SetAttribute("MisionCazadorActiva", e.cazador.estado == "activa")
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

-- ============================================================================
-- INICIALIZACIÓN DE MISIONES DEL CAZADOR POR FASES (5 -> 15 -> 30)
-- ============================================================================
HunterQuestService.OnEntregarRecompensa = function(player: Player, tipoEnemigo: string, fase: number, recompensa)
	sumar(player, "Oro", recompensa.oro)
	sumar(player, "XP", recompensa.xp)
	print(string.format("[Cazador] %s completó Fase %d de %s (+%d Oro, +%d XP)", player.Name, fase, tipoEnemigo, recompensa.oro, recompensa.xp))
end

HunterQuestService:Iniciar()

local function enviarProgreso(player: Player, mensaje: string?)
	local e = estadoDe(player)
	sincronizarAtributosMision(player)

	local mision: string? = nil
	local titulo = ""
	local progreso = 0
	local meta = 0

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
		mision, titulo, progreso, meta = "Mercader", "Recolectar Tela, Cuarzo y Savia", e.mercader.progreso, objetivo(player, "MisionMercader")
	elseif principal == "cazador" then
		mision, titulo, progreso, meta = "Cazador", "Derrotar criaturas y bandidos", e.cazador.progreso, objetivo(player, "MisionCazador")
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

-- BindableEvents internos
local EventosInternos = ReplicatedStorage:FindFirstChild("EventosInternos")
if not EventosInternos then
	EventosInternos = Instance.new("Folder")
	EventosInternos.Name = "EventosInternos"
	EventosInternos.Parent = ReplicatedStorage
end

local OnEnemigoDerrotado = Instance.new("BindableEvent")
OnEnemigoDerrotado.Name = "OnEnemigoDerrotado"
OnEnemigoDerrotado.Parent = EventosInternos

local OnRecursoRecolectado = Instance.new("BindableEvent")
OnRecursoRecolectado.Name = "OnRecursoRecolectado"
OnRecursoRecolectado.Parent = EventosInternos

OnEnemigoDerrotado.Event:Connect(function(player: Player, nombreEnemigo: string, xpGanado: number, oroGanado: number)
	if not player or not player.Parent then
		return
	end

	-- Registra la baja automáticamente en los contratos de caza (Golem, Lobo, Araña, Bandido)
	HunterQuestService:RegistrarBaja(player, nombreEnemigo)

	local st = estadoDe(player).cazador
	local meta = objetivo(player, "MisionCazador")
	local mensaje = string.format("%s derrotado: +%d XP, +%d Oro", nombreEnemigo, xpGanado, oroGanado)
	if st.estado == "activa" and st.progreso < meta then
		st.progreso += 1
		estadoDe(player).ultima = "cazador"
		mensaje = string.format("Caza %d/%d - +%d XP, +%d Oro", st.progreso, meta, xpGanado, oroGanado)
	end
	enviarProgreso(player, mensaje)
end)

OnRecursoRecolectado.Event:Connect(function(player: Player, tipoRecurso: string, xpGanado: number, oroGanado: number)
	if not player or not player.Parent then
		return
	end
	local st = estadoDe(player).mercader
	local meta = objetivo(player, "MisionMercader")
	local mensaje = string.format("+1 %s (+%d XP, +%d Oro)", tipoRecurso, xpGanado, oroGanado)
	if st.estado == "activa" and st.progreso < meta then
		st.progreso += 1
		estadoDe(player).ultima = "mercader"
		mensaje = string.format("Recursos %d/%d (+1 %s)", st.progreso, meta, tipoRecurso)
	end
	enviarProgreso(player, mensaje)
end)

--------------------------------------------------------------------------------
-- Dialogo de Misiones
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
			enviarProgreso(player, string.format("Mision entregada! +%d Oro y +%d XP - proxima meta %d", oro, xp, objetivo(player, "MisionMercader")))
		else
			enviarProgreso(player, string.format("Te faltan %d recursos (Tela, Cuarzo o Savia).", meta - st.progreso))
		end
	else
		st.estado = "activa"
		st.progreso = 0
		enviarProgreso(player, string.format("Mision aceptada: recolecta %d recursos (Tela, Cuarzo o Savia) con E.", meta))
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
			enviarProgreso(player, string.format("Mision entregada! +%d Oro y +%d XP - proxima meta %d", oro, xp, objetivo(player, "MisionCazador")))
		else
			enviarProgreso(player, string.format("Te faltan %d enemigos por derrotar.", meta - st.progreso))
		end
	else
		st.estado = "activa"
		st.progreso = 0
		enviarProgreso(player, string.format("Mision aceptada: derrota %d criaturas o bandidos.", meta))
	end
end

local function conectarPrompt(npc: Instance?, nombrePrompt: string, accion: (Player) -> ())
	if not npc then
		return
	end
	local torso = npc:FindFirstChild("Torso") or npc:FindFirstChild("HumanoidRootPart")
	local prompt = torso and torso:FindFirstChild(nombrePrompt)
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Triggered:Connect(accion)
	end
end

conectarPrompt(npcMercader, "HablarMercader", hablarMercader)
conectarPrompt(npcCazador, "HablarCazador", hablarCazador)

local function solicitarHablar(player: Player, npcId: any)
	if type(npcId) ~= "string" then
		return
	end
	if npcId == "Mercader" and npcMercader and npcMercader:IsA("Model") and cercaDe(player, npcMercader:GetPivot().Position, 18) then
		hablarMercader(player)
	elseif npcId == "Cazador" and npcCazador and npcCazador:IsA("Model") and cercaDe(player, npcCazador:GetPivot().Position, 18) then
		hablarCazador(player)
	end
end

AceptarMision.OnServerEvent:Connect(solicitarHablar)
EntregarMision.OnServerEvent:Connect(solicitarHablar)

--------------------------------------------------------------------------------
-- Ciclo de vida del jugador
--------------------------------------------------------------------------------

local function alEntrarJugador(player: Player)
	if estados[player] then
		return
	end
	estadoDe(player)
	sincronizarAtributosMision(player)
	task.delay(1.2, function()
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
end)