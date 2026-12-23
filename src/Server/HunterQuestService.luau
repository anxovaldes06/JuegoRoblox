--!strict
-- HunterQuestService (ServerScriptService.HunterQuestService)
-- Sistema centralizado de Misiones del Cazador por tipo de enemigo:
--   Contratos separados, en orden de dificultad: "Duende", "Bandido", "Araña", "Lobo", "Golem", "GolemCarbon",
--   "TrolCaverna", "GuardianAmatista" y "EspirituAmatista" (el menu los agrupa por nivel de la presa).
--   Flujo por enemigo: Aceptar (5) -> Completar y Entregar -> Matar 15 -> Entregar -> Matar 30 -> Entregar
--   Las recompensas siguen la misma curva que el balance de ConfigEnemigos (Nv 1 -> Nv 8).
--   "GolemCarbon" (Gólem de Carbón, zona sur) es un contrato aparte: sus bajas NO cuentan para "Golem".
--   (2026-12-23) Contratos GENERALES "Esqueleto" (cuentan Guerreros y Arqueros) y "DuendeEspora" (cuentan los cinco Duendes
--   de Esporas). Van en la pestana de su nivel (Esqueletos en NIVEL 8, Duendes de Esporas en NIVEL 1-2)
--   y solo aparecen cuando esos enemigos ya se pueden cazar sin limite (REQUISITOS: La Parca derrotada / mision del Demoledor completada).
--   Se pueden tener VARIOS contratos en curso a la vez (uno por tipo de presa) y el progreso se guarda en
--   DataStore (MisionesCazador_v1), asi que se conserva al salir y al volver a entrar.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local ConfigEnemigos = require(ReplicatedStorage:WaitForChild("ConfigEnemigos"))

local storeCaza = DataStoreService:GetDataStore("MisionesCazador_v1")
local MAX_REINTENTOS = 3
local INTERVALO_AUTOGUARDADO = 180

local datosCargados: { [Player]: boolean } = {}
local datosSucios: { [Player]: boolean } = {}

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

HunterQuestService.ENEMIGOS = { "Duende", "Bandido", "Araña", "Lobo", "Golem", "GolemCarbon", "TrolCaverna", "GuardianAmatista", "EspirituAmatista", "Esqueleto", "DuendeEspora" }
HunterQuestService.METAS_FASE = { 5, 15, 30 }

local PLURALES: { [string]: string } = {
	Duende = "Duendes",
	Bandido = "Bandidos",
	["Araña"] = "Arañas",
	Lobo = "Lobos",
	Golem = "Gólems de Cuarzo",
	GolemCarbon = "Gólems de Carbón",
	TrolCaverna = "Troles de las Cavernas",
	GuardianAmatista = "Guardianes de Amatista",
	EspirituAmatista = "Espíritus Amatista",
	Esqueleto = "Esqueletos",
	DuendeEspora = "Duendes de Esporas",
}
HunterQuestService.PLURALES = PLURALES

-- tiposModelo: contratos que cuentan varios enemigos (la recompensa sale de su media)
local ICONOS_NPC: { [string]: { texto: string, color: Color3, idMenu: string, tipoModelo: string, tiposModelo: { string }? } } = {
	Duende = { texto = "DUENDES", color = Color3.fromRGB(70, 110, 40), idMenu = "Caza_Duende", tipoModelo = "Goblin" },
	Bandido = { texto = "BANDIDOS", color = Color3.fromRGB(132, 62, 52), idMenu = "Caza_Bandido", tipoModelo = "Bandido" },
	["Araña"] = { texto = "ARAÑAS", color = Color3.fromRGB(84, 58, 102), idMenu = "Caza_Arana", tipoModelo = "Arana" },
	Lobo = { texto = "LOBOS", color = Color3.fromRGB(92, 86, 78), idMenu = "Caza_Lobo", tipoModelo = "Lobo" },
	Golem = { texto = "GÓLEMS", color = Color3.fromRGB(72, 108, 126), idMenu = "Caza_Golem", tipoModelo = "Golem" },
	GolemCarbon = { texto = "CARBÓN", color = Color3.fromRGB(120, 56, 30), idMenu = "Caza_GolemCarbon", tipoModelo = "GolemCarbon" },
	TrolCaverna = { texto = "TROL", color = Color3.fromRGB(96, 104, 88), idMenu = "Caza_TrolCaverna", tipoModelo = "TrolCaverna" },
	GuardianAmatista = { texto = "GUARDIÁN", color = Color3.fromRGB(112, 70, 152), idMenu = "Caza_GuardianAmatista", tipoModelo = "GuardianAmatista" },
	EspirituAmatista = { texto = "ESPÍRITU", color = Color3.fromRGB(78, 58, 122), idMenu = "Caza_EspirituAmatista", tipoModelo = "EspirituAmatista" },
	Esqueleto = { texto = "ESQUELETOS", color = Color3.fromRGB(120, 116, 104), idMenu = "Caza_Esqueleto", tipoModelo = "EsqueletoGuerrero", tiposModelo = { "EsqueletoGuerrero", "EsqueletoArquero" } },
	DuendeEspora = { texto = "ESPORAS", color = Color3.fromRGB(116, 62, 128), idMenu = "Caza_DuendeEspora", tipoModelo = "DuendeEspora" },
}

-- Campo del Perfil y valor desde el que se ofrece el contrato
local REQUISITOS: { [string]: { campo: string, minimo: number } } = {
	Esqueleto = { campo = "JefeCementerioInvocado", minimo = 1 }, -- modo farmeo del Cementerio (SistemaCura)
	DuendeEspora = { campo = "MisionMinero", minimo = 4 }, -- mision del Demoledor completada: reaparecen sin limite
}

local function desbloqueado(player: Player, enemigo: string): boolean
	local r = REQUISITOS[enemigo]
	if not r then
		return true
	end
	local perfil = player:FindFirstChild("Perfil")
	local v = perfil and perfil:FindFirstChild(r.campo)
	return v ~= nil and v:IsA("IntValue") and v.Value >= r.minimo
end

-- Recompensa de cada fase (5 / 15 / 30 bajas), escalada con la dificultad de la presa.
-- (2026-12-09) Rebalanceo: se CALCULA a partir de la XP y el Oro por baja de ConfigEnemigos, asi el contrato
-- sigue siempre a la curva de enemigos: cada fase paga el 50% de la XP y el 35% del Oro de las bajas que pide
-- (un +50% / +35% sobre lo que ya dan esas bajas), redondeado a 5. Antes era una tabla fija (Oro x0.7, XP x1.5
-- de la primera curva) que pagaba proporcionalmente mucho mas por los Duendes que por las presas de elite.
local FACTOR_XP_CONTRATO = 0.5
local FACTOR_ORO_CONTRATO = 0.35

local function redondear5(n: number): number
	return math.max(5, math.floor(n / 5 + 0.5) * 5)
end

local function calcularRecompensas(): { [string]: { RecompensaFase } }
	local tabla: { [string]: { RecompensaFase } } = {}
	for _, nombre in ipairs(HunterQuestService.ENEMIGOS) do
		local icono = ICONOS_NPC[nombre]
		local xpMedia, oroMedio, n = 0, 0, 0
		for _, tipo in ipairs(if icono then icono.tiposModelo or { icono.tipoModelo } else {}) do
			local cfg = ConfigEnemigos.TIPOS[tipo]
			if cfg then
				xpMedia += cfg.xp
				oroMedio += cfg.oro
				n += 1
			end
		end
		if n > 0 then
			local fases: { RecompensaFase } = {}
			for i, meta in ipairs(HunterQuestService.METAS_FASE) do
				fases[i] = {
					oro = redondear5(meta * oroMedio / n * FACTOR_ORO_CONTRATO),
					xp = redondear5(meta * xpMedia / n * FACTOR_XP_CONTRATO),
				}
			end
			tabla[nombre] = fases
		end
	end
	return tabla
end

HunterQuestService.RECOMPENSAS = calcularRecompensas()

HunterQuestService.OnEntregarRecompensa = nil :: ((player: Player, tipoEnemigo: string, fase: number, recompensa: RecompensaFase) -> ())?

local progresoJugadores: { [Player]: { [string]: DatosCadena } } = {}
local ultimoEnemigoJugador: { [Player]: string } = {}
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

local function esParteDeArgonTest(inst: Instance): boolean
	local actual: Instance? = inst
	while actual and actual ~= Workspace do
		if string.find(string.lower(actual.Name), "argon", 1, true) then
			return true
		end
		actual = actual.Parent
	end
	return false
end

local function desactivarSpawnsArgonTest()
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("SpawnLocation") and esParteDeArgonTest(desc) then
			desc.Enabled = false
		end
	end
end

local function obtenerDestinoPlaza(): CFrame
	-- 1. Buscar un SpawnLocation real de la base (ignorando ArgonTest)
	local spawnElegido: SpawnLocation? = nil
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("SpawnLocation") and not esParteDeArgonTest(desc) then
			local nombreLower = string.lower(desc.Name)
			if string.find(nombreLower, "plaza", 1, true) or string.find(nombreLower, "base", 1, true) then
				spawnElegido = desc
				break
			end
			if not spawnElegido and desc.Enabled then
				spawnElegido = desc
			end
		end
	end
	if spawnElegido then
		return spawnElegido.CFrame + Vector3.new(0, 4, 0)
	end

	-- 2. Buscar un modelo o parte llamada Plaza / Base / Aldea
	for _, nombreZona in ipairs({ "Plaza", "Base", "Aldea", "SpawnPlaza" }) do
		local zona = Workspace:FindFirstChild(nombreZona, true)
		if zona and not esParteDeArgonTest(zona) then
			if zona:IsA("BasePart") then
				return zona.CFrame + Vector3.new(0, 4, 0)
			elseif zona:IsA("Model") then
				return zona:GetPivot() + Vector3.new(0, 4, 0)
			end
		end
	end

	-- 3. Usar los NPCs de la aldea como referencia directa de la base
	for _, nombreNPC in ipairs({ "NPC_Mercader", "NPC_Cazador", "NPC_Herrero" }) do
		local npc = Workspace:FindFirstChild(nombreNPC, true)
		if npc and not esParteDeArgonTest(npc) then
			if npc:IsA("Model") then
				return npc:GetPivot() * CFrame.new(0, 3, -8)
			elseif npc:IsA("BasePart") then
				return npc.CFrame * CFrame.new(0, 3, -8)
			end
		end
	end

	return CFrame.new(0, 6, 0)
end

local CLAVES_CONTRATO: { [string]: boolean } = {}
local CLAVES_MENU: { [string]: string } = {} -- id del menu -> contrato
for _, enemigo in ipairs(HunterQuestService.ENEMIGOS) do
	CLAVES_CONTRATO[enemigo] = true
end

-- Los nombres internos de ConfigEnemigos que no coinciden con la clave del contrato
local CONTRATO_DE_TIPO: { [string]: string } = { Goblin = "Duende", Arana = "Araña", EsqueletoGuerrero = "Esqueleto", EsqueletoArquero = "Esqueleto" }
for enemigo, info in pairs(ICONOS_NPC) do
	CLAVES_MENU[info.idMenu] = enemigo
end

-- Acepta la clave del contrato ("Duende", "TrolCaverna"...), el id del menu ("Caza_GolemCarbon") o el
-- nombre del modelo ("Goblin", "Arana", "EspirituAmatista"...). ConfigEnemigos resuelve el tipo real;
-- aqui solo se traduce su nombre interno (Goblin -> Duende, Arana -> Araña) a la clave del contrato.
local function normalizarEnemigo(tipo: string): string?
	if CLAVES_CONTRATO[tipo] then
		return tipo
	end
	if CLAVES_MENU[tipo] then
		return CLAVES_MENU[tipo]
	end
	local modelo = ConfigEnemigos.tipoDeNombre(tipo)
	if not modelo then
		return nil
	end
	local clave = CONTRATO_DE_TIPO[modelo] or modelo
	return if CLAVES_CONTRATO[clave] then clave else nil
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

function HunterQuestService:ObtenerUltimoEnemigo(player: Player): string?
	return ultimoEnemigoJugador[player]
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

local function clave(player: Player): string
	return "jugador_" .. tostring(player.UserId)
end

local function conReintentos<T>(operacion: () -> T): (boolean, any)
	local ok, resultado
	for intento = 1, MAX_REINTENTOS do
		ok, resultado = pcall(operacion)
		if ok then
			return true, resultado
		end
		if intento < MAX_REINTENTOS then
			task.wait(intento * 1.5)
		end
	end
	return false, resultado
end

local function cargarProgreso(player: Player)
	local estado = crearEstadoInicial()
	local ok, guardado = conReintentos(function()
		return storeCaza:GetAsync(clave(player))
	end)

	-- El jugador pudo salir mientras esperabamos al DataStore: no resucitar su progreso.
	if not player.Parent then
		return
	end

	if not ok then
		warn("[HunterQuestService] Error al cargar datos de " .. player.Name .. ": " .. tostring(guardado))
		progresoJugadores[player] = estado
		datosCargados[player] = false
		return
	end

	if type(guardado) == "table" then
		for _, enemigo in ipairs(HunterQuestService.ENEMIGOS) do
			local g = guardado[enemigo]
			if type(g) == "table" then
				local fase = if type(g.fase) == "number"
					then math.clamp(math.floor(g.fase), 1, #HunterQuestService.METAS_FASE)
					else 1
				local objetivo = HunterQuestService.METAS_FASE[fase] or 5
				local progreso = if type(g.progreso) == "number"
					then math.clamp(math.floor(g.progreso), 0, objetivo)
					else 0
				local completada = g.completada == true
				local estadoTexto: EstadoContrato = "Disponible"

				if completada then
					estadoTexto = "Completada"
					progreso = objetivo
				elseif g.estado == "EnCurso" or g.estado == "ListaParaEntregar" then
					estadoTexto = g.estado
				end

				estado[enemigo] = {
					estado = estadoTexto,
					fase = fase,
					progreso = progreso,
					objetivo = objetivo,
					completada = completada,
				}
			end
		end
	end

	progresoJugadores[player] = estado
	datosCargados[player] = true
	datosSucios[player] = false
	notificarCliente(player)
end

local function guardarProgreso(player: Player, forzar: boolean?)
	if not datosCargados[player] then
		return
	end
	if not forzar and not datosSucios[player] then
		return
	end

	local estado = progresoJugadores[player]
	if not estado then
		return
	end

	local copia: { [string]: DatosCadena } = {}
	for _, enemigo in ipairs(HunterQuestService.ENEMIGOS) do
		local c = estado[enemigo]
		if c then
			copia[enemigo] = {
				estado = c.estado,
				fase = c.fase,
				progreso = c.progreso,
				objetivo = c.objetivo,
				completada = c.completada,
			}
		end
	end

	local ok, err = conReintentos(function()
		return storeCaza:UpdateAsync(clave(player), function()
			return copia
		end)
	end)

	if ok then
		datosSucios[player] = false
	else
		warn("[HunterQuestService] Error al guardar datos de " .. player.Name .. ": " .. tostring(err))
	end
end

function HunterQuestService:AceptarContrato(player: Player, tipoEnemigo: string): boolean
	local enemigo = normalizarEnemigo(tipoEnemigo)
	if not enemigo then
		return false
	end
	local estadoJugador = self:ObtenerProgreso(player)
	local cadena = estadoJugador[enemigo]
	if not cadena or cadena.completada or cadena.estado ~= "Disponible" or not desbloqueado(player, enemigo) then
		return false
	end

	cadena.estado = "EnCurso"
	cadena.progreso = 0
	cadena.objetivo = HunterQuestService.METAS_FASE[cadena.fase] or 5
	ultimoEnemigoJugador[player] = enemigo
	datosSucios[player] = true

	notificarCliente(player, { ultimoEnemigo = enemigo })
	return true
end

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
		else { oro = 35, xp = 75 }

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

	if cadena.fase < #HunterQuestService.METAS_FASE then
		cadena.fase += 1
		cadena.progreso = 0
		cadena.objetivo = HunterQuestService.METAS_FASE[cadena.fase]
		cadena.estado = "EnCurso"
		ultimoEnemigoJugador[player] = enemigo
	else
		cadena.progreso = cadena.objetivo
		cadena.completada = true
		cadena.estado = "Completada"
		if ultimoEnemigoJugador[player] == enemigo then
			ultimoEnemigoJugador[player] = nil
		end
	end

	datosSucios[player] = true

	notificarCliente(player, {
		ultimoEnemigo = enemigo,
		faseEntregada = faseEntregada,
		recompensa = recompensa,
	})
	return true
end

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
	ultimoEnemigoJugador[player] = enemigo
	local listaParaEntregar = false

	if cadena.progreso >= cadena.objetivo then
		cadena.estado = "ListaParaEntregar"
		listaParaEntregar = true
	end

	datosSucios[player] = true

	notificarCliente(player, {
		ultimoEnemigo = enemigo,
		listaParaEntregar = listaParaEntregar,
	})
end

function HunterQuestService:ObtenerOpcionesMenu(player: Player): { { [string]: any } }
	local estadoJugador = self:ObtenerProgreso(player)
	local opciones: { { [string]: any } } = {}

	for _, enemigo in ipairs(HunterQuestService.ENEMIGOS) do
		local cadena = estadoJugador[enemigo]
		if cadena.estado == "Disponible" and not desbloqueado(player, enemigo) then
			continue
		end
		local plural = PLURALES[enemigo] or enemigo
		local metaInfo = ICONOS_NPC[enemigo]
		local tablaRec = HunterQuestService.RECOMPENSAS[enemigo]
		local rec = if tablaRec and tablaRec[cadena.fase] then tablaRec[cadena.fase] else { oro = 35, xp = 75 }
		local cfg = metaInfo and ConfigEnemigos.TIPOS[metaInfo.tipoModelo]
		local nivel = if cfg then cfg.nivel else 1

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
			else string.format("Misión %d/3: mata %d %s", cadena.fase, cadena.objetivo, string.lower(plural))

		table.insert(opciones, {
			id = metaInfo.idMenu,
			enemigo = enemigo,
			nivel = nivel,
			estadoContrato = cadena.estado,
			progreso = cadena.progreso,
			objetivo = cadena.objetivo,
			fase = cadena.fase,
			nombre = string.format("Caza de %s · Nv.%d", plural, nivel),
			descripcion = subtituloFase,
			detalleTexto = string.format("+%d Oro  ·  +%d XP", rec.oro, rec.xp),
			estado = estadoTexto,
			textoBoton = textoBoton,
			habilitado = habilitado,
			iconoTexto = metaInfo.texto,
			colorPreview = metaInfo.color,
			-- Retrato 3D del enemigo (lo publica RetratosEnemigos en ReplicatedStorage)
			vista = { tipo = "enemigo", id = enemigo },
		})
	end

	return opciones
end

-- El menu del Cazador agrupa los contratos por el nivel de la presa (una pestana por tramo).
local GRUPOS_NIVEL = {
	{ id = "Nv1_2", nombre = "NIVEL 1-2", minimo = 1, maximo = 2 },
	{ id = "Nv3_4", nombre = "NIVEL 3-4", minimo = 3, maximo = 4 },
	{ id = "Nv5_6", nombre = "NIVEL 5-6", minimo = 5, maximo = 6 },
	{ id = "Nv7", nombre = "NIVEL 7", minimo = 7, maximo = 7 },
	{ id = "Nv8", nombre = "NIVEL 8", minimo = 8, maximo = 99 }, -- Esqueletos (solo si hay algun contrato que mostrar)
}

function HunterQuestService:ObtenerSeccionesMenu(player: Player): { { [string]: any } }
	local todas = self:ObtenerOpcionesMenu(player)
	local secciones: { { [string]: any } } = {}
	for _, grupo in ipairs(GRUPOS_NIVEL) do
		local opciones: { { [string]: any } } = {}
		for _, opcion in ipairs(todas) do
			local nivel = opcion.nivel or 1
			if nivel >= grupo.minimo and nivel <= grupo.maximo then
				table.insert(opciones, opcion)
			end
		end
		if #opciones > 0 then
			table.insert(secciones, { id = grupo.id, nombre = grupo.nombre, opciones = opciones })
		end
	end
	return secciones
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
	desactivarSpawnsArgonTest()

	Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(cargarProgreso, player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		guardarProgreso(player, true)
		progresoJugadores[player] = nil
		ultimoEnemigoJugador[player] = nil
		ultimoTeleportPlaza[player] = nil
		datosCargados[player] = nil
		datosSucios[player] = nil
	end)

	for _, p in ipairs(Players:GetPlayers()) do
		if not progresoJugadores[p] then
			task.spawn(cargarProgreso, p)
		end
	end

	task.spawn(function()
		while true do
			task.wait(INTERVALO_AUTOGUARDADO)
			for _, p in ipairs(Players:GetPlayers()) do
				task.spawn(guardarProgreso, p, false)
			end
		end
	end)

	game:BindToClose(function()
		if RunService:IsStudio() then
			task.wait(1)
			return
		end
		local jugadores = Players:GetPlayers()
		local pendientes = #jugadores
		if pendientes == 0 then
			return
		end
		for _, p in ipairs(jugadores) do
			task.spawn(function()
				guardarProgreso(p, true)
				pendientes -= 1
			end)
		end
		local inicio = os.clock()
		while pendientes > 0 and (os.clock() - inicio) < 25 do
			task.wait(0.1)
		end
	end)

	ObtenerEstadoCaza.OnServerInvoke = function(player: Player)
		return self:ObtenerProgreso(player)
	end

	VolverAPlaza.OnServerEvent:Connect(function(player: Player)
		local ahora = os.clock()
		if ultimoTeleportPlaza[player] and (ahora - ultimoTeleportPlaza[player]) < 3 then
			return
		end
		ultimoTeleportPlaza[player] = ahora

		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") then
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.CFrame = obtenerDestinoPlaza()
		end
	end)
end

return HunterQuestService