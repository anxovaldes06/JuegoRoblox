--!strict
-- Misiones del Cazador (contratos separados por presa y por fases: 5 -> 15 -> 30; Duende, Bandido, Araña, Lobo,
-- Golem de Cuarzo, Golem de Carbon, Trol de las Cavernas, Guardian de Amatista y Espiritu Amatista). Se pueden
-- llevar varios contratos a la vez y el HUD los lista.
-- (2026-12-02) El Mercader ya NO da misiones: solo comercia (pestanas COMPRAR / VENDER de SistemaEconomia). La
-- antigua mision "Recolectar Tela y Savia" se aceptaba en silencio al pulsar E sobre el Mercader y quedaba como
-- mision fantasma en el HUD; se ha retirado y la Tela y la Savia se recogen libremente con E. Aqui solo queda
-- el aviso "+1 Tela (+XP, +Oro)" de cada recogida.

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

-- AceptarMision / EntregarMision: remotes antiguos; hoy solo abren el menu del Cazador
local AceptarMision = asegurarRemote("AceptarMision")
local EntregarMision = asegurarRemote("EntregarMision")
local ProgresoActualizado = asegurarRemote("ProgresoActualizado")
local AbrirMenuNPC = asegurarRemote("AbrirMenuNPC")
local AccionMenuNPC = asegurarRemote("AccionMenuNPC")

local npcCazador = Workspace:FindFirstChild("NPC_Cazador")

local iniciados: { [Player]: boolean } = {}

-- Plurales por tipo de presa (los comparte HunterQuestService para no duplicar la tabla)
local PLURALES_CAZA: { [string]: string } = HunterQuestService.PLURALES

-- Nombre visible de un enemigo a partir del nombre de su modelo ("Goblin" -> "Duende").
local function nombreVisibleEnemigo(nombreModelo: string): string
	local tipo = ConfigEnemigos.tipoDeNombre(nombreModelo)
	local cfg = if tipo then ConfigEnemigos.TIPOS[tipo] else nil
	return if cfg then cfg.nombreMostrar else nombreModelo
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
	player:SetAttribute("MisionCazadorActiva", tieneContratoCazadorActivo(player))
	-- Atributos de la antigua mision del Mercader: se limpian por si quedaba alguno
	player:SetAttribute("MisionRecursosActiva", nil)
end

local function stat(player: Player, nombre: string): IntValue?
	local stats = player:FindFirstChild("leaderstats")
	return stats and stats:FindFirstChild(nombre) :: IntValue?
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

-- Todos los contratos de caza abiertos o listos para entregar (varios a la vez). El HUD los lista en este orden:
-- primero los listos para entregar, luego el contrato que el jugador tocó por última vez y después el resto.
local function listarMisiones(player: Player): { { [string]: any } }
	local lista: { { [string]: any } } = {}
	local progresoCaza = HunterQuestService:ObtenerProgreso(player)
	local reciente = HunterQuestService:ObtenerUltimoEnemigo(player)
	local incluidos: { [string]: boolean } = {}

	local function agregar(enemigo: string, prioridad: number)
		local c = progresoCaza[enemigo]
		if incluidos[enemigo] or not c or (c.estado ~= "EnCurso" and c.estado ~= "ListaParaEntregar") then
			return
		end
		incluidos[enemigo] = true
		local plural = PLURALES_CAZA[enemigo] or enemigo
		local listaParaEntregar = c.estado == "ListaParaEntregar"
		table.insert(lista, {
			mision = "Cazador",
			tipo = "caza",
			enemigo = enemigo,
			titulo = if listaParaEntregar
				then string.format("Entregar caza de %s", plural)
				else string.format("Cazar %s (Fase %d/3)", plural, c.fase),
			progreso = c.progreso,
			meta = c.objetivo,
			fase = c.fase,
			lista = listaParaEntregar,
			prioridad = if listaParaEntregar then 1 else prioridad,
		})
	end

	if reciente then
		agregar(reciente, 2)
	end
	for _, enemigo in ipairs(HunterQuestService.ENEMIGOS) do
		agregar(enemigo, 3)
	end

	table.sort(lista, function(a, b)
		if a.prioridad ~= b.prioridad then
			return a.prioridad < b.prioridad
		end
		return (a.titulo :: string) < (b.titulo :: string)
	end)
	return lista
end

local function enviarProgreso(player: Player, mensaje: string?)
	sincronizarAtributosMision(player)
	local misiones = listarMisiones(player)

	-- Campos "legacy" (una sola mision) para lo que aun los lea: la primera de la lista
	local primera = misiones[1]
	ProgresoActualizado:FireClient(player, {
		misiones = misiones,
		mision = if primera then primera.mision else nil,
		titulo = if primera then primera.titulo else "",
		progreso = if primera then primera.progreso else 0,
		meta = if primera then primera.meta else 0,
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

	-- Registra la baja en los contratos de caza activos
	HunterQuestService:RegistrarBaja(player, nombreEnemigo)

	local mensaje = string.format("%s derrotado: +%d XP, +%d Oro", nombreVisibleEnemigo(nombreEnemigo), xpGanado, oroGanado)
	enviarProgreso(player, mensaje)
end)

-- Recogida de Tela o Savia con E (SistemaEconomia): solo el aviso, ya no cuenta para ninguna mision
OnRecursoRecolectado.Event:Connect(function(player: Player, tipoRecurso: string, xpGanado: number, oroGanado: number)
	if not player or not player.Parent then
		return
	end
	enviarProgreso(player, string.format("+1 %s (+%d XP, +%d Oro)", tipoRecurso, xpGanado, oroGanado))
end)

--------------------------------------------------------------------------------
-- Menu del Cazador
--------------------------------------------------------------------------------

local function abrirMenuCazador(player: Player)
	local secciones = HunterQuestService:ObtenerSeccionesMenu(player)
	local activos = #listarMisiones(player)
	AbrirMenuNPC:FireClient(player, {
		tipo = "Cazador",
		titulo = "CONTRATOS DEL CAZADOR",
		resumen = string.format(
			"Presa por nivel: 5 → 15 → 30 bajas. Puedes llevar varios contratos a la vez (%d en curso). Vuelve a hablar conmigo para entregar.",
			activos
		),
		secciones = secciones,
		-- Lista plana (compatibilidad) por si algun lector antiguo espera "opciones"
		opciones = HunterQuestService:ObtenerOpcionesMenu(player),
	})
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

-- El prompt HablarMercader solo abre la tienda (SistemaEconomia).
conectarPrompt(npcCazador, "HablarCazador", abrirMenuCazador)

local function solicitarHablar(player: Player, npcId: any)
	if npcId ~= "Cazador" then
		return
	end
	if not npcCazador or not npcCazador:IsA("Model") or cercaDe(player, npcCazador:GetPivot().Position, 20) then
		abrirMenuCazador(player)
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
	if iniciados[player] then
		return
	end
	iniciados[player] = true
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
	iniciados[player] = nil
end)
