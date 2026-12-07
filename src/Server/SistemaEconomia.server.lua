--!strict
-- Recoleccion libre de Tela y Savia (con E), Tienda, Herreria y Pase de Batalla.
-- (Cuarzo, Carbon y Hierro solo se pican con el Pico: Mineria. La fundicion de Hierro + Carbon en el horno y
-- la forja de armadura de hierro en el yunque de la Herreria estan en SistemaForjaHierro.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Comercio = require(ReplicatedStorage:WaitForChild("Comercio"))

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

local Aviso = asegurarRemote("Aviso")
local AbrirTienda = asegurarRemote("AbrirTienda")
local AbrirHerreria = asegurarRemote("AbrirHerreria")
local CatalogoTienda = asegurarRemote("CatalogoTienda")
local CatalogoHerreria = asegurarRemote("CatalogoHerreria")
local Comprar = asegurarRemote("Comprar")
local MejorarHerreria = asegurarRemote("MejorarHerreria")
local PedirCatalogo = asegurarRemote("PedirCatalogo")
local PedirHerreria = asegurarRemote("PedirHerreria")
local PedirPase = asegurarRemote("PedirPase")
local ReclamarPase = asegurarRemote("ReclamarPase")
local EstadoPase = asegurarRemote("EstadoPase")
local Recolectar = asegurarRemote("Recolectar")
local UsarPocion = asegurarRemote("UsarPocion")

local COOLDOWN_RECURSO = 18
local ALCANCE_RECOLECCION = 14
local ALCANCE_HERRERO = 18

-- Recoleccion: Oro x0.7; la XP por recurso se mantiene (solo sube en contratos y pase).
local RECOMPENSA_RECURSO: { [string]: { xp: number, oro: number } } = {
	Tela = { xp = 20, oro = 11 },
	Savia = { xp = 25, oro = 14 },
}

--------------------------------------------------------------------------------
-- Utilidades de perfil y stats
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
-- Herreria (Mejora de Espada y Escudo a cambio de Oro)
--------------------------------------------------------------------------------

local function precioEspada(player: Player): number
	return 85 + (valor(player, "Afilado") - 1) * 65
end

local function precioEscudo(player: Player): number
	return 85 + (valor(player, "NivelEscudo") - 1) * 65
end

-- Mejora de la Maza con pinchos (solo si se tiene el botin del Trol) y refuerzo de cada ranura de armadura.
-- Los tres refuerzos de armadura suman +1 Defensa por nivel mientras haya una pieza puesta en su ranura
-- (SistemaInventario los incluye en DefensaArmadura).
local BONO_DANO_MEJORA = 4
local MEJORA_ARMADURA: { [string]: { campo: string, pieza: string } } = {
	Casco = { campo = "MejoraCasco", pieza = "Casco" },
	Coraza = { campo = "MejoraCoraza", pieza = "Coraza" },
	Pernera = { campo = "MejoraPerneras", pieza = "Perneras" },
}

local function precioMaza(player: Player): number
	return 120 + (math.max(1, valor(player, "NivelMaza")) - 1) * 90
end

local function nivelMejoraArmadura(player: Player, tipo: string): number
	local def = MEJORA_ARMADURA[tipo]
	return if def then math.max(0, valor(player, def.campo)) else 0
end

local function precioMejoraArmadura(player: Player, tipo: string): number
	return 113 + nivelMejoraArmadura(player, tipo) * 75
end

local function generarHerreria(player: Player)
	local oroActual = valorStat(player, "Oro")
	local nvEspada = math.max(1, valor(player, "Afilado"))
	local nvEscudo = math.max(1, valor(player, "NivelEscudo"))
	local cEspada = precioEspada(player)
	local cEscudo = precioEscudo(player)

	return {
		oro = oroActual,
		items = {
			{
				id = "Espada",
				nombre = string.format("Forjar Espada (Nivel %d -> %d)", nvEspada, nvEspada + 1),
				detalle = string.format("Aumenta +4 de dano con espada (Bono actual: +%d)", nvEspada * 4),
				costoOro = cEspada,
				puede = oroActual >= cEspada,
			},
			{
				id = "Escudo",
				nombre = string.format("Reforzar Escudo (Nivel %d -> %d)", nvEscudo, nvEscudo + 1),
				detalle = "Escudo [F]: -6% enfriamiento, -1 estamina al alzarlo y +1 Defensa",
				costoOro = cEscudo,
				puede = oroActual >= cEscudo,
			},
		},
	}
end

local function enviarHerreria(player: Player)
	CatalogoHerreria:FireClient(player, generarHerreria(player))
end

local cooldownForja: { [Player]: number } = {}

local function cercaDeNPC(player: Player, nombre: string, alcance: number): boolean
	local npc = Workspace:FindFirstChild(nombre)
	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not npc or not raiz or not npc:IsA("Model") then
		return true
	end
	return (raiz.Position - npc:GetPivot().Position).Magnitude <= alcance
end

local function forjarEquipo(player: Player, equipoId: any)
	if type(equipoId) ~= "string" then
		return
	end
	local oroActual = valorStat(player, "Oro")
	if equipoId == "Espada" then
		local costo = precioEspada(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente para mejorar la Espada")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, "Afilado", 1)
		Aviso:FireClient(player, string.format("Espada mejorada a Nivel %d (-%d Oro)", valor(player, "Afilado"), costo))
	elseif equipoId == "Escudo" then
		local costo = precioEscudo(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente para mejorar el Escudo")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, "NivelEscudo", 1)
		sumarPerfil(player, "Defensa", 1)
		Aviso:FireClient(player, string.format("Escudo mejorado a Nivel %d (-%d Oro)", valor(player, "NivelEscudo"), costo))
	elseif equipoId == "Maza" then
		-- (2026-12-06) 1 = la lleva, -1 = guardada en el almacen de Paco: en los dos casos es suya
		if valor(player, "TieneMazaPinchos") == 0 then
			Aviso:FireClient(player, "Necesitas la Maza con pinchos (botín del Trol de las Cavernas)")
			return
		end
		local costo = precioMaza(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente para mejorar la Maza")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, "NivelMaza", 1)
		Aviso:FireClient(
			player,
			string.format(
				"Maza mejorada a Nivel %d (+%d daño base, x2.2 en el mazazo) (-%d Oro)",
				valor(player, "NivelMaza"),
				BONO_DANO_MEJORA,
				costo
			)
		)
	else
		local def = MEJORA_ARMADURA[equipoId]
		if not def then
			return
		end
		local costo = precioMejoraArmadura(player, equipoId)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente para reforzar la armadura")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, def.campo, 1)
		Aviso:FireClient(
			player,
			string.format(
				"%s reforzada a Nivel %d (+1 Defensa con la pieza puesta) (-%d Oro)",
				def.pieza,
				nivelMejoraArmadura(player, equipoId),
				costo
			)
		)
	end

	enviarHerreria(player)
end

MejorarHerreria.OnServerEvent:Connect(function(player: Player, equipoId: any)
	local ahora = os.clock()
	if ahora - (cooldownForja[player] or 0) < 0.25 then
		return
	end
	cooldownForja[player] = ahora
	if not cercaDeNPC(player, "NPC_Herrero", ALCANCE_HERRERO) then
		Aviso:FireClient(player, "Acercate al Herrero para forjar")
		return
	end
	forjarEquipo(player, equipoId)
end)

PedirHerreria.OnServerEvent:Connect(function(player: Player)
	enviarHerreria(player)
end)

--------------------------------------------------------------------------------
-- Pociones de Curacion
-- Una sola logica de compra para el catalogo de la Tienda (MenuJuego) y el menu del Mercader
-- (MenuNPCs). El uso se pide con el RemoteEvent UsarPocion (tecla R o boton del HUD).
--------------------------------------------------------------------------------

-- Precios de compra x1.5. Afilado y NivelEscudo se dejan igual (85 + (nivel-1)*65).
local PRECIO_POCION = 53
local MAX_POCIONES = 20 -- debe coincidir con EstadisticasJugador
local FRACCION_CURACION = 0.5 -- 50% de la vida maxima...
local CURACION_MINIMA = 60 -- ...con un minimo de +60 HP
local COOLDOWN_POCION = 2

local function precioPocion(): number
	return PRECIO_POCION
end

local function curacionPocion(humanoid: Humanoid): number
	return math.max(CURACION_MINIMA, math.floor(humanoid.MaxHealth * FRACCION_CURACION))
end

-- Consumible: se puede comprar tantas veces como se quiera (hasta MAX_POCIONES en el inventario).
-- No pasa por ObjetosUnicos: es un contador del Perfil, no una Tool unica.
local function comprarPocion(player: Player): boolean
	if player:GetAttribute("DatosCargados") ~= true then
		Aviso:FireClient(player, "Tus datos aun se estan cargando")
		return false
	end
	if valor(player, "Pociones") >= MAX_POCIONES then
		Aviso:FireClient(player, string.format("Llevas el maximo de pociones (%d)", MAX_POCIONES))
		return false
	end
	local costo = precioPocion()
	if valorStat(player, "Oro") < costo then
		Aviso:FireClient(player, "Oro insuficiente para la Pocion de Curacion")
		return false
	end
	sumarStat(player, "Oro", -costo)
	sumarPerfil(player, "Pociones", 1)
	Aviso:FireClient(player, string.format("Pocion de Curacion comprada (-%d Oro). Usala desde el frasco del HUD [R]", costo))
	return true
end

local cooldownPocion: { [Player]: number } = {}
local ultimoAvisoPocion: { [Player]: number } = {}

-- Los avisos de rechazo se limitan para que mantener R pulsada no inunde el HUD
local function avisoPocion(player: Player, texto: string)
	local ahora = os.clock()
	if ahora - (ultimoAvisoPocion[player] or 0) < 0.8 then
		return
	end
	ultimoAvisoPocion[player] = ahora
	Aviso:FireClient(player, texto)
end

-- Validacion estricta en servidor: vivo, con pociones, sin la vida al 100% y fuera de cooldown.
-- El cliente no envia ningun dato: la cantidad curada y el descuento los decide solo el servidor.
UsarPocion.OnServerEvent:Connect(function(player: Player)
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	if os.clock() - (cooldownPocion[player] or 0) < COOLDOWN_POCION then
		avisoPocion(player, "Pocion en enfriamiento")
		return
	end
	if valor(player, "Pociones") <= 0 then
		avisoPocion(player, "No tienes pociones (comprala al Mercader)")
		return
	end
	if hum.Health >= hum.MaxHealth then
		avisoPocion(player, "Ya tienes la vida al maximo")
		return
	end

	cooldownPocion[player] = os.clock()
	sumarPerfil(player, "Pociones", -1)
	local antes = hum.Health
	hum.Health = math.min(hum.MaxHealth, hum.Health + curacionPocion(hum))
	local curado = math.floor(hum.Health - antes + 0.5)
	local restantes = valor(player, "Pociones")
	Aviso:FireClient(player, string.format("Pocion usada: +%d HP (quedan %d)", curado, restantes))
	UsarPocion:FireClient(player, { curado = curado, restantes = restantes })
end)

--------------------------------------------------------------------------------
-- Tienda (objetos y mejoras con Oro)
--------------------------------------------------------------------------------

local function precioEstamina(player: Player): number
	return 90 + (valor(player, "Estamina") - 1) * 68
end

local function precioFuerza(player: Player): number
	return 135 + math.max(0, math.floor((valorStat(player, "Fuerza") - 10) / 3)) * 83
end

local function precioDefensa(player: Player): number
	return 113 + (valor(player, "Defensa") - 1) * 75
end

local function generarCatalogo(player: Player)
	local oroActual = valorStat(player, "Oro")
	local items = {
		{
			id = "Pocion",
			nombre = "Pocion de Curacion",
			detalle = string.format("Cura el 50%% de la vida (min. %d HP). Tienes %d [R]", CURACION_MINIMA, valor(player, "Pociones")),
			costoOro = precioPocion(),
			puede = oroActual >= precioPocion() and valor(player, "Pociones") < MAX_POCIONES,
		},
		{
			id = "Fuerza",
			nombre = "Entrenamiento de Fuerza",
			detalle = string.format("Actual: %d (+5 Fuerza permanente)", valorStat(player, "Fuerza")),
			costoOro = precioFuerza(player),
			puede = oroActual >= precioFuerza(player),
		},
		{
			id = "Estamina",
			nombre = "Elixir de Estamina",
			detalle = string.format("Nivel %d (+10 Estamina maxima)", valor(player, "Estamina")),
			costoOro = precioEstamina(player),
			puede = oroActual >= precioEstamina(player),
		},
		{
			id = "Defensa",
			nombre = "Refuerzo de Armadura",
			detalle = string.format("Nivel %d (+1 Defensa)", valor(player, "Defensa")),
			costoOro = precioDefensa(player),
			puede = oroActual >= precioDefensa(player),
		},
	}
	return {
		oro = oroActual,
		items = items,
	}
end

local function enviarCatalogo(player: Player)
	CatalogoTienda:FireClient(player, generarCatalogo(player))
end

local cooldownCompra: { [Player]: number } = {}

Comprar.OnServerEvent:Connect(function(player: Player, itemId: any)
	if type(itemId) ~= "string" then
		return
	end
	local ahora = os.clock()
	if ahora - (cooldownCompra[player] or 0) < 0.2 then
		return
	end
	cooldownCompra[player] = ahora

	local oroActual = valorStat(player, "Oro")

	if itemId == "Pocion" or itemId == "PocionVida" then
		comprarPocion(player) -- misma compra que el menu del Mercader
	elseif itemId == "Fuerza" then
		local costo = precioFuerza(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarStat(player, "Fuerza", 5)
		Aviso:FireClient(player, string.format("Fuerza +5 (-%d Oro)", costo))
	elseif itemId == "Estamina" then
		local costo = precioEstamina(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, "Estamina", 1)
		Aviso:FireClient(player, string.format("Estamina mejorada (-%d Oro)", costo))
	elseif itemId == "Defensa" then
		local costo = precioDefensa(player)
		if oroActual < costo then
			Aviso:FireClient(player, "Oro insuficiente")
			return
		end
		sumarStat(player, "Oro", -costo)
		sumarPerfil(player, "Defensa", 1)
		Aviso:FireClient(player, string.format("Defensa +1 (-%d Oro)", costo))
	else
		return
	end

	enviarCatalogo(player)
end)

PedirCatalogo.OnServerEvent:Connect(function(player: Player)
	enviarCatalogo(player)
end)

--------------------------------------------------------------------------------
-- Pase de Batalla
--------------------------------------------------------------------------------

local NIVELES_PASE = 10

-- Pase: Oro x0.7 y XP x1.5 (mismo criterio que contratos y subida de nivel).
local function recompensaPase(tier: number): (number, number)
	return math.floor(120 * tier * 0.7), math.floor(60 * tier * 1.5)
end

local function construirEstadoPase(player: Player)
	local nivel = valorStat(player, "Nivel")
	local reclamado = valor(player, "PaseReclamado")
	local tiers = {}
	for i = 1, NIVELES_PASE do
		local requisito = i * 2
		local oroPase, xpPase = recompensaPase(i)
		local estado = if i <= reclamado
			then "reclamado"
			elseif nivel >= requisito then "disponible"
			else "bloqueado"
		table.insert(tiers, {
			tier = i,
			requisito = requisito,
			oro = oroPase,
			xp = xpPase,
			estado = estado,
		})
	end
	return {
		nivel = nivel,
		reclamado = reclamado,
		maxTiers = NIVELES_PASE,
		tiers = tiers,
	}
end

PedirPase.OnServerEvent:Connect(function(player: Player)
	EstadoPase:FireClient(player, construirEstadoPase(player))
end)

ReclamarPase.OnServerEvent:Connect(function(player: Player)
	local nivel = valorStat(player, "Nivel")
	local reclamado = valor(player, "PaseReclamado")
	local siguiente = reclamado + 1
	if siguiente > NIVELES_PASE then
		Aviso:FireClient(player, "Pase completado al 100%")
		return
	end
	if nivel < siguiente * 2 then
		Aviso:FireClient(player, string.format("Requiere Nivel %d para reclamar", siguiente * 2))
		return
	end
	local oroPase, xpPase = recompensaPase(siguiente)
	sumarPerfil(player, "PaseReclamado", 1)
	sumarStat(player, "Oro", oroPase)
	sumarStat(player, "XP", xpPase)
	Aviso:FireClient(player, string.format("Recompensa Pase %d reclamada: +%d Oro, +%d XP", siguiente, oroPase, xpPase))
	EstadoPase:FireClient(player, construirEstadoPase(player))
end)

--------------------------------------------------------------------------------
-- Recoleccion en MapaMedieval (Tela y Savia con tecla E)
-- (2026-12-02) Libre: ya no hace falta ninguna mision (el Mercader no da misiones). Lo recogido son
-- materiales de la mochila (Perfil.Tela / Perfil.Savia) que se venden al Mercader.
-- El Cuarzo NO se recoge con E: igual que el Carbon, solo se obtiene picando su veta con el Pico
-- (Mineria). Aqui solo se limpian los prompts antiguos que pudieran quedar en esas vetas.
--------------------------------------------------------------------------------

local nodosRegistrados: { [Model]: { tipo: string, partes: { [BasePart]: number }, prompt: ProximityPrompt } } = {}

-- Aviso al HUD (SistemaMisiones muestra "+1 Tela (+XP, +Oro)")
local function notificarRecurso(player: Player, tipoRecurso: string, xp: number, oro: number)
	local internos = ReplicatedStorage:FindFirstChild("EventosInternos")
	local bindable = internos and internos:FindFirstChild("OnRecursoRecolectado")
	if bindable and bindable:IsA("BindableEvent") then
		bindable:Fire(player, tipoRecurso, xp, oro)
	end
end

local function esParteRecolectable(parte: BasePart, tipo: string): boolean
	if tipo == "Savia" then
		return string.find(parte.Name, "Savia", 1, true) ~= nil
			or string.find(parte.Name, "Cubo", 1, true) ~= nil
			or string.find(parte.Name, "Espita", 1, true) ~= nil
	elseif tipo == "Tela" then
		return string.find(parte.Name, "Tela", 1, true) ~= nil
			or string.find(parte.Name, "Capullo", 1, true) ~= nil
			or string.find(parte.Name, "HiloTela", 1, true) ~= nil
	end
	return true
end

local function ocultarRecurso(modelo: Model)
	local info = nodosRegistrados[modelo]
	if not info then
		return
	end
	modelo:SetAttribute("Disponible", false)
	info.prompt.Enabled = false
	for parte, _ in pairs(info.partes) do
		if parte.Parent then
			parte.Transparency = 1
			parte.CanQuery = false
		end
	end
	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc:IsA("PointLight") then
			desc.Enabled = false
		end
	end
end

local function restaurarRecurso(modelo: Model)
	local info = nodosRegistrados[modelo]
	if not info then
		return
	end
	modelo:SetAttribute("Disponible", true)
	info.prompt.Enabled = true
	for parte, transOriginal in pairs(info.partes) do
		if parte.Parent then
			parte.Transparency = transOriginal
			parte.CanQuery = true
		end
	end
	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc:IsA("PointLight") then
			desc.Enabled = true
		end
	end
end

local function procesarRecoleccion(player: Player, modelo: Model)
	local info = nodosRegistrados[modelo]
	if not info or not modelo:GetAttribute("Disponible") then
		return
	end
	-- Veta agotada a golpe de Pico (Mineria): no se puede recolectar hasta que se regenere
	if modelo:GetAttribute("Agotada") == true then
		Aviso:FireClient(player, "Esta veta esta agotada: espera a que vuelva a brillar")
		return
	end

	local raiz = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not raiz then
		return
	end

	local posNodo = modelo:GetPivot().Position
	if (raiz.Position - posNodo).Magnitude > ALCANCE_RECOLECCION then
		return
	end

	ocultarRecurso(modelo)

	local tipo = info.tipo
	local recompensa = RECOMPENSA_RECURSO[tipo] or { xp = 20, oro = 11 }

	sumarPerfil(player, tipo, 1)
	sumarStat(player, "XP", recompensa.xp)
	sumarStat(player, "Oro", recompensa.oro)
	notificarRecurso(player, tipo, recompensa.xp, recompensa.oro)

	task.delay(COOLDOWN_RECURSO, function()
		if modelo.Parent then
			restaurarRecurso(modelo)
		end
	end)
end

local function registrarNodoRecurso(modelo: Model, tipo: string)
	if nodosRegistrados[modelo] then
		return
	end

	local partes: { [BasePart]: number } = {}
	local anclaPrompt: BasePart? = nil

	for _, desc in ipairs(modelo:GetDescendants()) do
		if desc:IsA("BasePart") and esParteRecolectable(desc, tipo) then
			partes[desc] = desc.Transparency
			if not anclaPrompt then
				anclaPrompt = desc
			end
		end
	end

	if not anclaPrompt then
		anclaPrompt = modelo:FindFirstChildWhichIsA("BasePart")
	end
	if not anclaPrompt then
		return
	end

	local prompt = anclaPrompt:FindFirstChild("PromptRecolectar") :: ProximityPrompt?
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = "PromptRecolectar"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.ActionText = "Recolectar"
		prompt.ObjectText = tipo
		prompt.HoldDuration = 0.25
		prompt.MaxActivationDistance = 11
		prompt.RequiresLineOfSight = false
		prompt.Parent = anclaPrompt
	end

	modelo:SetAttribute("Disponible", true)
	modelo:SetAttribute("TipoRecurso", tipo)

	nodosRegistrados[modelo] = {
		tipo = tipo,
		partes = partes,
		prompt = prompt,
	}

	prompt.Triggered:Connect(function(player: Player)
		procesarRecoleccion(player, modelo)
	end)
end

local function configurarZonasRecoleccion(mapa: Instance)
	-- 1. ZonaTela: Nodos de tela y arboles con TieneTela
	local zonaTela = mapa:FindFirstChild("ZonaTela")
	if zonaTela then
		for _, desc in ipairs(zonaTela:GetDescendants()) do
			if desc:IsA("Model") then
				if desc:GetAttribute("TipoRecurso") == "Tela" or string.find(desc.Name, "NodoTela", 1, true) or desc:GetAttribute("TieneTela") then
					registrarNodoRecurso(desc, "Tela")
				end
			end
		end
	end

	-- 2. Cuarzo y Carbon: NO se recogen con E (solo con el Pico, Mineria). Se quitan los prompts de
	--    recoleccion que pudieran haber quedado guardados en sus vetas.
	for _, desc in ipairs(mapa:GetDescendants()) do
		if desc:IsA("ProximityPrompt") and desc.Name == "PromptRecolectar" then
			local veta = desc:FindFirstAncestorWhichIsA("Model")
			local tipo = veta and veta:GetAttribute("TipoRecurso")
			if tipo == "Cuarzo" or tipo == "Carbon" or tipo == "Hierro" then
				desc:Destroy()
			end
		end
	end

	-- 3. ZonaBosque: Unico bosque de lobos con arboles seleccionados de savia
	local zonaBosque = mapa:FindFirstChild("ZonaBosque")
	if zonaBosque then
		for _, desc in ipairs(zonaBosque:GetDescendants()) do
			if desc:IsA("Model") then
				if desc:GetAttribute("TieneSavia") or string.find(desc.Name, "ArbolSavia", 1, true) then
					registrarNodoRecurso(desc, "Savia")
				end
			end
		end
	end
end

Recolectar.OnServerEvent:Connect(function(player: Player, objetivo: any)
	if typeof(objetivo) == "Instance" then
		local modelo = if objetivo:IsA("Model") then objetivo else objetivo:FindFirstAncestorOfClass("Model")
		if modelo and nodosRegistrados[modelo] then
			procesarRecoleccion(player, modelo)
		end
	end
end)

local mapaInicial = Workspace:FindFirstChild("MapaMedieval")
if mapaInicial then
	configurarZonasRecoleccion(mapaInicial)
end

Workspace.ChildAdded:Connect(function(child)
	if child.Name == "MapaMedieval" then
		task.wait(0.2)
		configurarZonasRecoleccion(child)
	end
end)

-- ============================================================================
-- MENU VISUAL UNIFICADO PARA NPC_Mercader Y NPC_Herrero (con secciones)
-- ============================================================================
-- El servidor envia TODAS las secciones de golpe y el cliente dibuja la pestana que el jugador elija:
--   * Mercader: COMPRAR (pociones y elixir de estamina) y VENDER (materiales de recoleccion, de uno en uno
--     o todo de golpe). Precios en ReplicatedStorage.Comercio.
--   * Herrero: ARMAS (espada, escudo y maza) y ARMADURAS (refuerzo de Casco, Coraza y Perneras).
-- Tras cada accion se vuelve a enviar el menu completo con los datos al dia. El menu del Cazador (contratos
-- de caza agrupados por nivel) lo envia SistemaMisiones.
local AbrirMenuNPC = asegurarRemote("AbrirMenuNPC")
local AccionMenuNPC = asegurarRemote("AccionMenuNPC")

local function iconoMaterial(id: string): { [string]: any }
	return { tipo = "material", id = id }
end

-- Icono 3D del refuerzo de una ranura de armadura: pieza GENERICA de acero (MedievalUI.modeloArmaduraGenerica),
-- porque el refuerzo es de la ranura y vale para cualquier pieza que se ponga en ella.
local function iconoArmadura(_player: Player, tipo: string): { [string]: any }
	return { tipo = "armaduraGenerica", id = tipo }
end

local function seccionComprar(player: Player): { [string]: any }
	local oro = valorStat(player, "Oro")
	local pociones = valor(player, "Pociones")
	local cPocion = precioPocion()
	local lleno = pociones >= MAX_POCIONES
	local cEst = precioEstamina(player)
	local nvEst = math.max(1, valor(player, "Estamina"))
	return {
		id = "Comprar",
		nombre = "COMPRAR",
		opciones = {
			{
				id = "Pocion",
				nombre = "Poción de Curación",
				descripcion = string.format("Cura el 50%% de tu vida (mín. %d HP). Se usa desde el frasco del HUD [R].", CURACION_MINIMA),
				detalleTexto = string.format("Llevas %d de %d", pociones, MAX_POCIONES),
				vista = iconoMaterial("PocionCuracion"),
				costeTexto = string.format("%d Oro", cPocion),
				estado = if lleno then "AL MÁXIMO" elseif oro >= cPocion then "DISPONIBLE" else "ORO INSUFICIENTE",
				textoBoton = if lleno then "LLENO" else "COMPRAR",
				habilitado = oro >= cPocion and not lleno,
			},
			{
				id = "Estamina",
				nombre = string.format("Elixir de Estamina · Nv.%d", nvEst),
				descripcion = "Sube la estamina máxima: aguantas más con el escudo y en combate.",
				detalleTexto = string.format("Nv.%d → Nv.%d · +10 estamina", nvEst, nvEst + 1),
				vista = iconoMaterial("ElixirEstamina"),
				costeTexto = string.format("%d Oro", cEst),
				estado = if oro >= cEst then "DISPONIBLE" else "ORO INSUFICIENTE",
				textoBoton = "COMPRAR",
				habilitado = oro >= cEst,
			},
		},
	}
end

local function seccionVender(player: Player): { [string]: any }
	local opciones: { { [string]: any } } = {}
	for _, m in ipairs(Comercio.VENTA) do
		local cantidad = valor(player, m.id)
		local hay = cantidad > 0
		table.insert(opciones, {
			id = "Vender:" .. m.id,
			nombre = m.nombre,
			descripcion = m.descripcion,
			detalleTexto = string.format("Tienes %d  ·  %d Oro por unidad", cantidad, m.precio),
			vista = iconoMaterial(m.id),
			costeTexto = string.format("%d Oro c/u", m.precio),
			estado = if hay then "EN VENTA" else "NO TIENES",
			textoBoton = if hay then "VENDER 1" else "SIN MATERIAL",
			habilitado = hay,
			botonSecundario = if cantidad > 1
				then { id = "VenderTodo:" .. m.id, texto = string.format("VENDER TODO (%d)", cantidad) }
				else nil,
		})
	end
	return { id = "Vender", nombre = "VENDER", opciones = opciones }
end

local function seccionArmas(player: Player): { [string]: any }
	local oro = valorStat(player, "Oro")
	local nvEspada = math.max(1, valor(player, "Afilado"))
	local nvEscudo = math.max(1, valor(player, "NivelEscudo"))
	local nvMaza = math.max(1, valor(player, "NivelMaza"))
	local cEsp = precioEspada(player)
	local cEsc = precioEscudo(player)
	local cMaza = precioMaza(player)
	local tieneMaza = valor(player, "TieneMazaPinchos") ~= 0 -- 1 o -1 (guardada en el almacen de Paco)
	return {
		id = "Armas",
		nombre = "ARMAS",
		opciones = {
			{
				id = "Espada",
				nombre = string.format("Espada · Nv.%d", nvEspada),
				descripcion = "Aumenta el daño de todos tus golpes.",
				detalleTexto = string.format("Nv.%d → Nv.%d  ·  +4 daño", nvEspada, nvEspada + 1),
				vista = { tipo = "arma", id = "Espada", nivel = nvEspada + 1 },
				costeTexto = string.format("%d Oro", cEsp),
				estado = if oro >= cEsp then "DISPONIBLE" else "ORO INSUFICIENTE",
				textoBoton = "MEJORAR",
				habilitado = oro >= cEsp,
			},
			{
				id = "Escudo",
				nombre = string.format("Escudo · Nv.%d", nvEscudo),
				descripcion = "Escudo [F]: menos enfriamiento y menos estamina al alzarlo.",
				detalleTexto = string.format("Nv.%d → Nv.%d  ·  +1 Defensa", nvEscudo, nvEscudo + 1),
				vista = { tipo = "escudo", id = "Escudo", nivel = nvEscudo + 1 },
				costeTexto = string.format("%d Oro", cEsc),
				estado = if oro >= cEsc then "DISPONIBLE" else "ORO INSUFICIENTE",
				textoBoton = "MEJORAR",
				habilitado = oro >= cEsc,
			},
			{
				id = "Maza",
				nombre = string.format("Maza con pinchos · Nv.%d", nvMaza),
				descripcion = if tieneMaza
					then "Golpe seco y pesado (x2.2 el daño de la espada, más lento)."
					else "Botín del Trol de las Cavernas: cae un 10% de las veces.",
				detalleTexto = if tieneMaza
					then string.format("Nv.%d → Nv.%d  ·  +%d daño base", nvMaza, nvMaza + 1, BONO_DANO_MEJORA)
					else "Consigue la Maza para poder mejorarla",
				vista = { tipo = "arma", id = "MazaConPinchos", nivel = nvMaza },
				costeTexto = if tieneMaza then string.format("%d Oro", cMaza) else "Sin maza",
				estado = if not tieneMaza then "BLOQUEADA" elseif oro >= cMaza then "DISPONIBLE" else "ORO INSUFICIENTE",
				textoBoton = if tieneMaza then "MEJORAR" else "SIN MAZA",
				habilitado = tieneMaza and oro >= cMaza,
			},
		},
	}
end

local function seccionArmaduras(player: Player): { [string]: any }
	local oro = valorStat(player, "Oro")
	local opciones: { { [string]: any } } = {}
	for _, tipo in ipairs({ "Casco", "Coraza", "Pernera" }) do
		local def = MEJORA_ARMADURA[tipo]
		local nivel = nivelMejoraArmadura(player, tipo)
		local costo = precioMejoraArmadura(player, tipo)
		table.insert(opciones, {
			id = tipo,
			nombre = string.format("Refuerzo de %s · Nv.%d", def.pieza, nivel),
			descripcion = "+1 Defensa a la pieza puesta en la ranura de " .. string.lower(def.pieza) .. ".",
			detalleTexto = string.format("Nv.%d → Nv.%d  ·  Defensa +%d", nivel, nivel + 1, nivel + 1),
			vista = iconoArmadura(player, tipo),
			costeTexto = string.format("%d Oro", costo),
			estado = if oro >= costo then "DISPONIBLE" else "ORO INSUFICIENTE",
			textoBoton = "REFORZAR",
			habilitado = oro >= costo,
		})
	end
	return { id = "Armaduras", nombre = "ARMADURAS", opciones = opciones }
end

local function enviarMenuNPC(player: Player, tipo: string)
	local oro = valorStat(player, "Oro")

	if tipo == "Herrero" then
		-- La fundicion (horno [E]: 1 Hierro + 1 Carbon -> 1 Lingote) y la forja de armadura de hierro (yunque [E])
		-- las gestiona SistemaForjaHierro con sus propios prompts; aqui se recuerdan los materiales.
		AbrirMenuNPC:FireClient(player, {
			tipo = "Herrero",
			titulo = "HERRERO · FORJA DE EQUIPO",
			resumen = string.format(
				"Oro: %d   ·   Espada Nv.%d   ·   Escudo Nv.%d   ·   Maza Nv.%d   ·   Hierro %d / Carbón %d / Lingotes %d",
				oro,
				math.max(1, valor(player, "Afilado")),
				math.max(1, valor(player, "NivelEscudo")),
				math.max(1, valor(player, "NivelMaza")),
				valor(player, "Hierro"),
				valor(player, "Carbon"),
				valor(player, "LingoteHierro")
			),
			secciones = { seccionArmas(player), seccionArmaduras(player) },
		})
	elseif tipo == "Mercader" then
		AbrirMenuNPC:FireClient(player, {
			tipo = "Mercader",
			titulo = "MERCADER",
			resumen = string.format("Oro: %d   ·   Pociones: %d/%d", oro, valor(player, "Pociones"), MAX_POCIONES),
			-- (2026-12-02) El Mercader solo comercia: no da misiones (las misiones son del Cazador)
			secciones = { seccionComprar(player), seccionVender(player) },
		})
	end
	-- El menu del Cazador (contratos por fases) lo gestiona SistemaMisiones.
end

local NPCS_MENU: { [string]: string } = {
	Herrero = "NPC_Herrero",
	Mercader = "NPC_Mercader",
	Cazador = "NPC_Cazador",
}

-- Venta de un material de recoleccion (Cuarzo, Carbon, Tela, Savia, Hierro o Lingote). Acepta la cantidad
-- pedida por el cliente pero la valida contra el Perfil: nunca se vende lo que no se tiene.
local function venderMaterial(player: Player, materialId: string, todo: boolean)
	local m = Comercio.materialVenta(materialId)
	if not m then
		return
	end
	local cantidad = valor(player, materialId)
	if cantidad <= 0 then
		Aviso:FireClient(player, "No tienes " .. m.nombre .. " para vender")
		return
	end
	local n = if todo then cantidad else 1
	sumarPerfil(player, materialId, -n)
	local ganancia = m.precio * n
	sumarStat(player, "Oro", ganancia)
	Aviso:FireClient(player, string.format("%s x%d vendido: +%d Oro", m.nombre, n, ganancia))
end

AccionMenuNPC.OnServerEvent:Connect(function(player: Player, tipo: any, idAccion: any)
	if type(tipo) ~= "string" or type(idAccion) ~= "string" then
		return
	end
	if tipo == "Cazador" then
		return -- los contratos de caza los procesa SistemaMisiones
	end
	local ahora = os.clock()
	if ahora - (cooldownForja[player] or 0) < 0.25 then
		return
	end
	cooldownForja[player] = ahora

	local nombreNPC = NPCS_MENU[tipo]
	if not nombreNPC then
		return
	end
	if not cercaDeNPC(player, nombreNPC, ALCANCE_HERRERO) then
		Aviso:FireClient(player, "Acercate al NPC para usar el menu")
		return
	end

	if tipo == "Herrero" then
		forjarEquipo(player, idAccion)
	elseif tipo == "Mercader" then
		if idAccion == "Pocion" then
			comprarPocion(player) -- misma compra que el catalogo de la Tienda
		elseif idAccion == "Estamina" then
			local c = precioEstamina(player)
			if valorStat(player, "Oro") >= c then
				sumarStat(player, "Oro", -c)
				sumarPerfil(player, "Estamina", 1)
				Aviso:FireClient(player, string.format("Elixir comprado: Estamina Nv.%d (-%d Oro)", valor(player, "Estamina"), c))
			else
				Aviso:FireClient(player, "Oro insuficiente para el Elixir de Estamina")
			end
		else
			-- "Vender:<material>" / "VenderTodo:<material>"
			local accion, material = string.match(idAccion, "^(%a+):(.+)$")
			if type(accion) == "string" and type(material) == "string" then
				if accion == "Vender" then
					venderMaterial(player, material, false)
				elseif accion == "VenderTodo" then
					venderMaterial(player, material, true)
				end
			end
		end
	end
	-- La mision del Cazador la gestiona SistemaMisiones mediante AceptarMision.
	enviarMenuNPC(player, tipo)
end)

local promptsMenuConectados: { [Instance]: boolean } = {}
local function conectarMenuPrompt(nombreNPC: string, nombrePrompt: string, tipoMenu: string)
	local function intentar(npc: Instance?)
		if not npc or promptsMenuConectados[npc] then
			return
		end
		local torso = npc:FindFirstChild("Torso") or npc:FindFirstChild("HumanoidRootPart") or npc:FindFirstChildWhichIsA("BasePart")
		local prompt = torso and torso:FindFirstChild(nombrePrompt)
		if not prompt or not prompt:IsA("ProximityPrompt") then
			return
		end
		promptsMenuConectados[npc] = true
		prompt.Triggered:Connect(function(player: Player)
			enviarMenuNPC(player, tipoMenu)
		end)
	end
	intentar(Workspace:FindFirstChild(nombreNPC))
	Workspace.ChildAdded:Connect(function(child)
		if child.Name == nombreNPC then
			task.wait(0.1)
			intentar(child)
		end
	end)
end

conectarMenuPrompt("NPC_Herrero", "HablarHerrero", "Herrero")
conectarMenuPrompt("NPC_Mercader", "HablarMercader", "Mercader")
-- NPC_Cazador: el prompt lo conecta SistemaMisiones para abrir los contratos de caza.

Players.PlayerRemoving:Connect(function(player)
	cooldownCompra[player] = nil
	cooldownForja[player] = nil
	cooldownPocion[player] = nil
	ultimoAvisoPocion[player] = nil
end)