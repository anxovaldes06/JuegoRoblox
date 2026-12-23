--!strict
-- Misiones del Cazador (contratos separados por presa y por fases: 5 -> 15 -> 30; Duende, Bandido, Araña, Lobo,
-- Golem de Cuarzo, Golem de Carbon, Trol de las Cavernas, Guardian de Amatista y Espiritu Amatista). Se pueden
-- llevar varios contratos a la vez y el HUD los lista.
-- (2026-12-02) El Mercader ya NO da misiones: solo comercia (pestanas COMPRAR / VENDER de SistemaEconomia). La
-- antigua mision "Recolectar Tela y Savia" se aceptaba en silencio al pulsar E sobre el Mercader y quedaba como
-- mision fantasma en el HUD; se ha retirado y la Tela y la Savia se recogen libremente con E. Aqui solo queda
-- el aviso "+1 Tela (+XP, +Oro)" de cada recogida.
-- (2026-12-05) Mision de historia Caballero Jinete <-> Mago Alfredo (Perfil.MisionJineteMago, la resuelven
-- SistemaJinete y SistemaMago): sus pasos 1..3 se anaden a la lista del HUD como una fila mas (mision =
-- "JineteMago", tipo = "historia", textoCuenta = "Paso N/3"), lista para entregar (dorada) con el Nucleo en el
-- paso 2 o en el paso 3. Los contratos del Cazador no cambian y los campos "legacy" siguen siendo los suyos.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local HunterQuestService = require(ServerScriptService:WaitForChild("HunterQuestService"))
local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos"))
local MisionMinero = require(ReplicatedStorage:WaitForChild("MisionMinero"))
local Progresion = require(ReplicatedStorage:WaitForChild("Progresion"))
local ArmaduraCuarzo = require(ReplicatedStorage:WaitForChild("ArmaduraCuarzo"))
local ArmaduraHierro = require(ReplicatedStorage:WaitForChild("ArmaduraHierro"))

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

-- Objetivo activo de la mision del Jinete y el Mago (nil si no esta en curso: 0 o 4)
local function valorPerfil(player: Player, nombre: string): number
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(nombre)
	return if v and v:IsA("IntValue") then v.Value else 0
end

local function misionJineteMago(player: Player): { [string]: any }?
	local paso = valorPerfil(player, "MisionJineteMago")
	if paso < 1 or paso > 3 then
		return nil
	end
	local nucleos = valorPerfil(player, "NucleoAmatista")
	local titulo: string
	local progreso = 0
	local lista = false
	if paso == 1 then
		titulo = "Jinete: habla con el Mago Alfredo"
	elseif paso == 2 then
		lista = nucleos >= 1
		progreso = math.min(nucleos, 1)
		titulo = if lista then "Mago: entrega el Núcleo de Amatista" else "Mago: consigue 1 Núcleo de Amatista"
	else
		lista = true
		progreso = 1
		titulo = "Vuelve con el Caballero Jinete"
	end
	return {
		mision = "JineteMago",
		tipo = "historia",
		paso = paso,
		titulo = titulo,
		progreso = progreso,
		meta = 1,
		textoCuenta = string.format("Paso %d/3", paso),
		lista = lista,
		-- Listo para entregar: arriba del todo; si no, tras los contratos listos y antes del resto
		prioridad = if lista then 0 else 1.5,
	}
end

-- (2026-12-07) Mision del Cura (SistemaCura): con Perfil.MisionCura = 1, derrotar los 5 esqueletos del Cementerio
-- (bits de Perfil.EsqueletosCementerio). Con los 5, lista para entregar al Cura.
local TOTAL_ESQUELETOS_CURA = 5
local function misionCura(player: Player): { [string]: any }?
	if valorPerfil(player, "MisionCura") ~= 1 then
		return nil
	end
	local mascara = valorPerfil(player, "EsqueletosCementerio")
	local hechos = 0
	for i = 0, TOTAL_ESQUELETOS_CURA - 1 do
		if bit32.btest(mascara, bit32.lshift(1, i)) then
			hechos += 1
		end
	end
	local lista = hechos >= TOTAL_ESQUELETOS_CURA
	return {
		mision = "Cura",
		tipo = "historia",
		titulo = if lista then "Vuelve con el Cura de la iglesia" else "Cura: derrota a los esqueletos del Cementerio",
		progreso = hechos,
		meta = TOTAL_ESQUELETOS_CURA,
		textoCuenta = string.format("%d/%d", hechos, TOTAL_ESQUELETOS_CURA),
		lista = lista,
		prioridad = if lista then 0 else 1.6,
	}
end

-- (2026-12-22) Mision del Demoledor (MisionMineroService): caza de los 5 Duendes de Esporas, reclamar la seta y entregarla
local function misionMinero(player: Player): { [string]: any }?
	local E = MisionMinero.ESTADO
	local estado = valorPerfil(player, MisionMinero.CAMPO_ESTADO)
	if estado == E.NoIniciada or estado == E.Completada then
		return nil
	end
	local hechos = MisionMinero.contar(valorPerfil(player, MisionMinero.CAMPO_DERROTADOS))
	local lista = estado == E.ConSeta_PendienteEntrega
	return {
		mision = "Minero",
		tipo = "historia",
		titulo = if lista
			then "Entrega la Seta misteriosa al Demoledor"
			elseif estado == E.ListaParaReclamarSeta then "Demoledor: reclama la seta al Duende Rey"
			else "Demoledor: derrota a los Duendes de Esporas",
		progreso = hechos,
		meta = MisionMinero.TOTAL,
		textoCuenta = string.format("%d/%d", hechos, MisionMinero.TOTAL),
		lista = lista,
		prioridad = if lista then 0 else 1.4,
	}
end

-- (2026-12-23) GUIA de la historia: cuando no hay ninguna mision de historia en curso, una fila del HUD dice cual es el
-- siguiente paso de la cadena (Demoledor -> Pico -> armaduras -> Jinete y Mago -> Cura -> La Parca). Se ensena al
-- acercarse al nivel recomendado, para no mandar a un novato a las Minas de Amatista.
local MARGEN_NIVEL_GUIA = 2
local function tieneTodas(player: Player, orden: { string }): number
	local n = 0
	for _, nombre in ipairs(orden) do
		if valorPerfil(player, "Tiene" .. nombre) ~= 0 then -- -1 = guardada en el almacen de Paco
			n += 1
		end
	end
	return n
end

local function guiaHistoria(player: Player): { [string]: any }?
	local nivelJugador = stat(player, "Nivel")
	local nivel = if nivelJugador then nivelJugador.Value else 1
	local M = Progresion.MISIONES
	local titulo: string, cuenta: string, progreso: number, meta: number = "", "", 0, 1
	local recomendado = 1

	if valorPerfil(player, MisionMinero.CAMPO_ESTADO) == MisionMinero.ESTADO.NoIniciada then
		titulo, recomendado = "Siguiente: habla con el Demoledor", M.Demoledor.nivel
	elseif valorPerfil(player, "MisionJineteMago") == 0 then
		local cuarzo, hierro = tieneTodas(player, ArmaduraCuarzo.ORDEN), tieneTodas(player, ArmaduraHierro.ORDEN)
		if valorPerfil(player, "TienePico") == 0 then
			titulo = "Siguiente: compra el Pico al Demoledor"
		elseif cuarzo < #ArmaduraCuarzo.ORDEN then
			titulo, progreso, meta = "Siguiente: armadura de Cuarzo (Picapedrero)", cuarzo, #ArmaduraCuarzo.ORDEN
			cuenta = string.format("%d/%d", cuarzo, meta)
		elseif hierro < #ArmaduraHierro.ORDEN then
			titulo, progreso, meta = "Siguiente: armadura de Hierro (Herrería)", hierro, #ArmaduraHierro.ORDEN
			cuenta = string.format("%d/%d", hierro, meta)
		else
			titulo, recomendado = "Siguiente: habla con el Caballero Jinete", M.JineteMago.nivel
		end
	elseif valorPerfil(player, "MisionJineteMago") == 4 and valorPerfil(player, "MisionCura") == 0 then
		titulo, recomendado = "Siguiente: habla con el Cura de la iglesia", M.Cura.nivel
	elseif valorPerfil(player, "MisionCura") == 2 and valorPerfil(player, "JefeCementerioInvocado") == 0 then
		titulo, recomendado = "La Parca: invócala de noche en el altar del Cementerio", M.Parca.nivel
	else
		return nil
	end
	if nivel < recomendado - MARGEN_NIVEL_GUIA then
		return nil
	end
	return {
		mision = "Guia",
		tipo = "historia",
		titulo = titulo,
		progreso = progreso,
		meta = meta,
		textoCuenta = if cuenta ~= "" then cuenta elseif recomendado > 1 then string.format("Nv. %d", recomendado) else "",
		lista = false,
		prioridad = 1.7,
	}
end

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

	-- Mision de historia del Jinete y el Mago (pasos 1..3)
	local historia = misionJineteMago(player)
	if historia then
		table.insert(lista, historia)
	end
	local cura = misionCura(player)
	if cura then
		table.insert(lista, cura)
	end
	local minero = misionMinero(player)
	if minero then
		table.insert(lista, minero)
	end
	if not (historia or cura or minero) then
		local guia = guiaHistoria(player)
		if guia then
			table.insert(lista, guia)
		end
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

	-- Campos "legacy" (una sola mision) para lo que aun los lea: el primer contrato de caza de la lista
	local primera: { [string]: any }? = nil
	for _, m in ipairs(misiones) do
		if m.tipo == "caza" then
			primera = m
			break
		end
	end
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
	local activos = 0
	for _, m in ipairs(listarMisiones(player)) do
		if m.tipo == "caza" then
			activos += 1
		end
	end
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
	-- Mision del Jinete y el Mago: el HUD se refresca al avanzar de paso o al conseguir / entregar un Nucleo
	task.spawn(function()
		local perfil = player:WaitForChild("Perfil", 30)
		if not perfil then
			return
		end
		local pendiente = false
		local function refrescar()
			if pendiente then
				return
			end
			pendiente = true
			task.defer(function()
				pendiente = false
				if player.Parent then
					enviarProgreso(player)
				end
			end)
		end
		for _, campo in ipairs({ "MisionJineteMago", "NucleoAmatista", "MisionCura", "EsqueletosCementerio", MisionMinero.CAMPO_ESTADO, MisionMinero.CAMPO_DERROTADOS,
			"JefeCementerioInvocado", "TienePico", "TieneCascoCuarzo", "TieneCorazaCuarzo", "TienePernerasCuarzo", "TieneCascoHierro", "TieneCorazaHierro", "TienePernerasHierro" }) do
			task.spawn(function()
				local v = perfil:WaitForChild(campo, 10)
				if v and v:IsA("IntValue") then
					v.Changed:Connect(refrescar)
				end
			end)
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
