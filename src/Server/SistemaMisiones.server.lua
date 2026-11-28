--!strict
-- Misiones del Mercader (Tela y Savia; Cuarzo y Carbon se pican con el Pico) y del Cazador (5 contratos separados por fases: 5 -> 15 -> 30;
-- Duende, Bandido, Araña, Lobo, Golem de Cuarzo y Golem de Carbon, en orden de dificultad).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local HunterQuestService = require(ServerScriptService:WaitForChild("HunterQuestService"))
local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos"))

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
local AbrirMenuNPC = asegurarRemote("AbrirMenuNPC")
local AccionMenuNPC = asegurarRemote("AccionMenuNPC")

local META_INICIAL = 5
local META_MAXIMA = 50
local PASO_META = 5

-- Curva nueva: Oro x0.7 y XP x1.5 (la subida de nivel cuesta n*150 XP).
local function recompensaMercader(meta: number): (number, number)
	return math.floor((60 + meta * 12) * 0.7), math.floor((40 + meta * 8) * 1.5)
end

local npcMercader = Workspace:FindFirstChild("NPC_Mercader")
local npcCazador = Workspace:FindFirstChild("NPC_Cazador")

type EstadoMision = { estado: string, progreso: number }
type EstadoJugador = { mercader: EstadoMision, ultima: string }
local estados: { [Player]: EstadoJugador } = {}

local PLURALES_CAZA: { [string]: string } = {
	Duende = "Duendes",
	Bandido = "Bandidos",
	["Araña"] = "Arañas",
	Lobo = "Lobos",
	Golem = "Gólems de Cuarzo",
	GolemCarbon = "Gólems de Carbón",
}

-- Nombre visible de un enemigo a partir del nombre de su modelo ("Goblin" -> "Duende").
local function nombreVisibleEnemigo(nombreModelo: string): string
	local tipo = ConfigEnemigos.tipoDeNombre(nombreModelo)
	local cfg = if tipo then ConfigEnemigos.TIPOS[tipo] else nil
	return if cfg then cfg.nombreMostrar else nombreModelo
end

local function estadoDe(player: Player): EstadoJugador
	local e = estados[player]
	if not e then
		e = {
			mercader = { estado = "inactiva", progreso = 0 },
			ultima = "",
		}
		estados[player] = e
	end
	return e
end

local function tieneContratoCazadorActivo(player: Player): boolean
	local progresoCaza = HunterQuestService:ObtenerProgreso(player)
	for _, enemigo in ipairs(HunterQuestService.ENEMIGOS) do
		local c = progresoCaza[enemigo]
		if c and (c.estado == "EnCurso" or c.estado == "ListaParaEntregar") then
			return true
		end
	end
	return false
end

local function sincronizarAtributosMision(player: Player)
	local e = estadoDe(player)
	player:SetAttribute("MisionRecursosActiva", e.mercader.estado == "activa")
	player:SetAttribute("MisionCazadorActiva", tieneContratoCazadorActivo(player))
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

local function obtenerContratoDestacado(player: Player): (string?, string, number, number)
	local progresoCaza = HunterQuestService:ObtenerProgreso(player)
	local reciente = HunterQuestService:ObtenerUltimoEnemigo(player)

	-- Prioridad 1: contrato listo para entregar
	for _, enemigo in ipairs(HunterQuestService.ENEMIGOS) do
		local c = progresoCaza[enemigo]
		if c and c.estado == "ListaParaEntregar" then
			local plural = PLURALES_CAZA[enemigo] or enemigo
			return "Cazador", string.format("Entregar caza de %s", plural), c.progreso, c.objetivo
		end
	end

	-- Prioridad 2: ultimo contrato de caza aceptado o golpeado
	if reciente and progresoCaza[reciente] and progresoCaza[reciente].estado == "EnCurso" then
		local c = progresoCaza[reciente]
		local plural = PLURALES_CAZA[reciente] or reciente
		return "Cazador", string.format("Cazar %s (Fase %d/3)", plural, c.fase), c.progreso, c.objetivo
	end

	-- Prioridad 3: cualquier otro contrato en curso
	for _, enemigo in ipairs(HunterQuestService.ENEMIGOS) do
		local c = progresoCaza[enemigo]
		if c and c.estado == "EnCurso" then
			local plural = PLURALES_CAZA[enemigo] or enemigo
			return "Cazador", string.format("Cazar %s (Fase %d/3)", plural, c.fase), c.progreso, c.objetivo
		end
	end

	return nil, "", 0, 0
end

local function enviarProgreso(player: Player, mensaje: string?)
	local e = estadoDe(player)
	sincronizarAtributosMision(player)

	local mision: string? = nil
	local titulo = ""
	local progreso = 0
	local meta = 0

	if e.mercader.estado == "activa" then
		mision = "Mercader"
		titulo = "Recolectar Tela y Savia"
		progreso = e.mercader.progreso
		meta = objetivo(player, "MisionMercader")
	else
		mision, titulo, progreso, meta = obtenerContratoDestacado(player)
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

	-- Registra la baja en los contratos de caza activos (Duende, Bandido, Araña, Lobo, Golem)
	HunterQuestService:RegistrarBaja(player, nombreEnemigo)

	local mensaje = string.format("%s derrotado: +%d XP, +%d Oro", nombreVisibleEnemigo(nombreEnemigo), xpGanado, oroGanado)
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
-- Dialogo y Menus de Misiones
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
			enviarProgreso(player, string.format("Te faltan %d recursos (Tela o Savia).", meta - st.progreso))
		end
	else
		st.estado = "activa"
		st.progreso = 0
		enviarProgreso(player, string.format("Mision aceptada: recolecta %d recursos (Tela o Savia) con E.", meta))
	end
end

local function abrirMenuCazador(player: Player)
	AbrirMenuNPC:FireClient(player, {
		tipo = "Cazador",
		titulo = "CONTRATOS DEL CAZADOR",
		resumen = "Elige una presa (5 -> 15 -> 30 bajas). Vuelve aqui para entregar y desbloquear la siguiente fase.",
		opciones = HunterQuestService:ObtenerOpcionesMenu(player),
	})
end

local function hablarCazador(player: Player)
	abrirMenuCazador(player)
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
	elseif npcId == "Cazador" then
		if not npcCazador or not npcCazador:IsA("Model") or cercaDe(player, npcCazador:GetPivot().Position, 20) then
			abrirMenuCazador(player)
		end
	end
end

AceptarMision.OnServerEvent:Connect(solicitarHablar)
EntregarMision.OnServerEvent:Connect(solicitarHablar)

AccionMenuNPC.OnServerEvent:Connect(function(player: Player, tipo: any, itemId: any)
	if tipo ~= "Cazador" or type(itemId) ~= "string" then
		return
	end
	if npcCazador and npcCazador:IsA("Model") and not cercaDe(player, npcCazador:GetPivot().Position, 22) then
		return
	end

	local procesado = HunterQuestService:ProcesarAccionCazador(player, itemId)
	if procesado then
		enviarProgreso(player, "Contrato de caza actualizado.")
		abrirMenuCazador(player)
	end
end)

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